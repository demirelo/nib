import AppKit

/// Only the Mac menu can start a check. Neither the browser helper nor the proofreader uses it.
enum NibUpdate: Equatable, Sendable {
    case current, ahead(String), available(String, URL), missing(String), limited, failed

    static let releases = URL(string: "https://github.com/demirelo/nib/releases")!
    static var request: URLRequest {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/demirelo/nib/releases/latest")!,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Nib-Update-Check", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        return request
    }

    static func check(installed: String) async -> NibUpdate {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 15
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (data, reply) = try await session.data(for: request)
            guard let http = reply as? HTTPURLResponse else { return .failed }
            return response(installed: installed, data: data, status: http.statusCode)
        } catch {
            return .failed
        }
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name, state, browser_download_url: String
        }
        let tag_name: String
        let draft, prerelease: Bool
        let assets: [Asset]
    }

    /// Nib publishes vMAJOR.MINOR.PATCH. Reject other tags before constructing any links.
    private static func version(_ text: String) -> [Int]? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == 3, numbers.allSatisfy({ $0 >= 0 }),
              numbers.map(String.init).joined(separator: ".") == text else { return nil }
        return numbers
    }

    static func response(installed: String, data: Data, status: Int) -> NibUpdate {
        if status == 403 || status == 429 { return .limited }
        guard status == 200, let release = try? JSONDecoder().decode(Release.self, from: data),
              !release.draft, !release.prerelease, release.tag_name.hasPrefix("v") else { return .failed }
        let latest = String(release.tag_name.dropFirst())
        guard let local = version(installed), let remote = version(latest) else { return .failed }
        if local == remote { return .current }
        guard local.lexicographicallyPrecedes(remote) else { return .ahead(latest) }
        // The release can be visible before the installer finishes uploading.
        let name = "Nib-\(latest).dmg"
        let url = releases.appendingPathComponent("download/v\(latest)/\(name)")
        guard release.assets.contains(where: {
            $0.name == name && $0.state == "uploaded" && $0.browser_download_url == url.absoluteString
        }) else { return .missing(latest) }
        return .available(latest, url)
    }
}

/// A single nonmodal window. Closing it cancels the request, even if it has nearly finished.
@MainActor
final class UpdateWindow: NSObject, NSWindowDelegate {
    private let installed: String
    private let check: @MainActor (String) async -> NibUpdate
    private let open: @MainActor (URL) -> Bool
    private let present: @MainActor (NSWindow) -> Void
    private var window: NSWindow?
    private var result: NibUpdate?
    private(set) var task: Task<Void, Never>?

    init(installed: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
         check: @escaping @MainActor (String) async -> NibUpdate = NibUpdate.check,
         open: @escaping @MainActor (URL) -> Bool = { NSWorkspace.shared.open($0) },
         present: @escaping @MainActor (NSWindow) -> Void = {
             NSApp.activate(ignoringOtherApps: true)
             $0.makeKeyAndOrderFront(nil)
         }) {
        self.installed = installed
        self.check = check
        self.open = open
        self.present = present
    }

    func addItem(to menu: NSMenu) {
        menu.addItem(withTitle: "Check for Updates…", action: #selector(show), keyEquivalent: "").symbol("arrow.down.circle").target = self
    }

    @objc private func show() {
        if let window { present(window); return }
        let panel = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Nib Updates"
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        window = panel
        start()
        panel.center()
        present(panel)
    }

    @objc private func start() {
        guard task == nil else { return }
        result = nil
        display("Checking for updates…", "Asking GitHub for the latest Nib release.", close: "Cancel")
        task = Task { [weak self, installed, check] in
            guard !Task.isCancelled else { return }
            let answer = await check(installed)
            guard let self, !Task.isCancelled else { return }
            self.task = nil
            self.result = answer
            switch answer {
            case .current:
                self.display("Nib is up to date", "You have the latest version, Nib \(installed).")
            case .ahead(let latest):
                self.display("No update needed", "You have Nib \(installed). The latest public release is \(latest).")
            case .available(let latest, _):
                self.display("Nib \(latest) is available", "You have Nib \(installed). Download the installer in your browser, then quit Nib and replace it in Applications.",
                             action: "Download \(latest)", close: "Later")
            case .missing(let latest):
                self.display("No installer for Nib \(latest) yet", "Try again later or check the release page in your browser.", action: "Try Again")
            case .limited:
                self.display("GitHub declined the check", "Try again later or view the releases in your browser.", action: "Try Again")
            case .failed:
                self.display("Couldn’t check for updates", "Check your internet connection and try again. You can also view the releases in your browser.", action: "Try Again")
            }
        }
    }

    private func display(_ heading: String, _ message: String, action: String? = nil, close: String = "Done") {
        guard let window else { return }
        let title = NSTextField(labelWithString: heading)
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        let body = NSTextField(wrappingLabelWithString: message)
        body.preferredMaxLayoutWidth = 356
        body.textColor = .secondaryLabelColor
        let controls = NSStackView()
        controls.orientation = .horizontal
        if result == nil {
            let spinner = NSProgressIndicator()
            spinner.style = .spinning
            spinner.controlSize = .small
            spinner.startAnimation(nil)
            controls.addArrangedSubview(spinner)
        } else {
            let notes = NSButton(title: "Releases", target: self, action: #selector(viewReleases))
            controls.addArrangedSubview(notes)
        }
        controls.addArrangedSubview(NSView())
        let done = NSButton(title: close, target: window, action: #selector(NSWindow.performClose(_:)))
        done.keyEquivalent = action == nil && result != nil ? "\r" : "\u{1b}"
        controls.addArrangedSubview(done)
        if let action {
            let button = NSButton(title: action, target: self, action: #selector(proceed))
            button.keyEquivalent = "\r"
            controls.addArrangedSubview(button)
        }
        let column = NSStackView(views: [title, body, controls])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 12
        column.setClippingResistancePriority(.required, for: .vertical)
        controls.setContentCompressionResistancePriority(.required, for: .vertical)
        let icon = NSImageView(image: NSApp.applicationIconImage)
        let row = NSStackView(views: [icon, column])
        row.orientation = .horizontal
        row.alignment = .top
        row.spacing = 14
        row.setClippingResistancePriority(.required, for: .vertical)
        row.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            row.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            row.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 18),
            row.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            column.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            icon.widthAnchor.constraint(equalToConstant: 60), icon.heightAnchor.constraint(equalToConstant: 60),
            column.widthAnchor.constraint(equalToConstant: 356),
            body.widthAnchor.constraint(equalTo: column.widthAnchor),
            controls.widthAnchor.constraint(equalTo: column.widthAnchor)
        ])
        let top = window.frame.maxY
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.setFrameTopLeftPoint(NSPoint(x: window.frame.minX, y: top))
    }

    @objc private func viewReleases() {
        openInBrowser(NibUpdate.releases)
    }

    @objc private func proceed() {
        if case .available(_, let url) = result { openInBrowser(url) }
        else { start() }
    }

    private func openInBrowser(_ url: URL) {
        if open(url) { window?.close() }
        else {
            display("Couldn’t open your browser", "Open github.com/demirelo/nib/releases in your browser to get the installer.")
        }
    }

    func windowWillClose(_ notification: Notification) {
        task?.cancel()
        task = nil
        window = nil
    }
}
