import AppKit

/// A rounded panel behind one step. It draws itself, so its colour follows light and dark mode.
private final class Card: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.quaternarySystemFill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12).fill()
    }
}

/// One model that a server on this Mac offers.
private struct Offer {
    let server: String
    let name: String

    /// People write the same server as localhost or as 127.0.0.1, with or without "/v1".
    private var address: String {
        ProofConfig.normalised(server).lowercased().replacingOccurrences(of: "://localhost", with: "://127.0.0.1")
    }
    func sameServer(_ other: Offer) -> Bool { address == other.address }
    func same(_ other: Offer) -> Bool { name == other.name && sameServer(other) }
}

/// The first correction works before the user grants access or selects a model.
@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private enum Page: Int { case start, browser, model }
    private var window: NSWindow?
    private var tabs: NSSegmentedControl!
    private var pages: [NSView] = []
    private var accessTitle: NSTextField!
    private var accessStatus: NSTextField!
    private var accessButton: NSButton!
    private var revealButton: NSButton!
    private var accessControls: NSStackView!
    private var closeButton: NSButton!
    private var browserStatus: NSTextField!
    private var timer: Timer?
    private var trusted: Bool?
    private var asked = false
    private var demoText: NSTextField!
    private var demoHint: NSTextField!
    private var demoButton: NSButton!
    private var corrected = false

    private var useApple: NSButton!
    private var useServer: NSButton!
    private var appleHint: NSTextField!
    private var modelPopup: NSPopUpButton!
    private var serverControls: NSStackView!
    private var lookButton: NSButton!
    private var modelNote: NSTextField!
    private var modelStatus: NSTextField!

    // The state of the model step. `showModel` draws the controls from these values and from nothing else,
    // so `render` can set them and needs no network.
    /// The saved choice. Only the server and the model count. Both empty means Apple's model.
    private var chosen = ProofConfig()
    /// The radio button the user selected. It can run ahead of `chosen`: a local model is saved
    /// only after one is found and its server answered.
    private var wantsServer = false
    /// The model the user picked in the pop-up button, while its save still runs or after it failed.
    private var picked: Offer?
    private var appleReady = true
    private var looking = false
    /// True when a server answered the last search, also when it has no models.
    private var answered = false
    private var offers: [Offer] = []
    /// The rows of the pop-up button, in order.
    private var listed: [Offer] = []
    private var checking = false
    private var problem: String?
    /// Counts the searches, so a slow answer of an old search does not replace a newer one.
    private var search = 0
    private var saving: Task<Void, Never>?

    /// Where Nib looks for a model server: the standard ports of Ollama and LM Studio.
    private static let servers = [(name: "Ollama", address: "http://127.0.0.1:11434"),
                                  (name: "LM Studio", address: "http://127.0.0.1:1234")]

    /// Asks macOS for the Accessibility permission. Set by the app delegate.
    var askAccessibility: (() -> Void)?
    /// Registers the browser helper. Returns the error text, or nil when it worked.
    var connectBrowsers: (() -> String?)?
    /// Opens the Extensions page of a supported browser. Returns the browser's name, or nil when there is none.
    var openExtensionsPage: (() -> String?)?
    /// Called after the model changes, so the app drops answers made with the old model.
    var onChange: (() -> Void)?

    /// The extension travels inside the app, so a copy from the disk image has it too.
    private var extensionFolder: URL? { BrowserExtension.bundled }

    func open() {
        if window == nil { build() }
        if window?.isVisible != true {
            asked = false
            corrected = false
            showAccess(AXIsProcessTrusted())
            showExample()
            display(.start)
        }
        refresh()
        if timer == nil {
            // The permission changes in System Settings, so the window looks again every second.
            let tick = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            RunLoop.main.add(tick, forMode: .common)
            timer = tick
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    func openBrowser() {
        open()
        display(.browser)
    }

    /// Render all paths with fixed examples, independent of this Mac's settings and permissions.
    func render() -> [(name: String, png: Data)] {
        if window == nil { build() }
        var pictures: [(name: String, png: Data)] = []
        func picture(_ name: String, _ page: Page) {
            display(page)
            if let data = window?.contentView?.png() { pictures.append((name, data)) }
        }
        asked = false
        corrected = false
        showAccess(false)
        showExample()
        picture("welcome", .start)
        tryExample()
        picture("welcome-tried", .start)
        asked = true
        showAccess(false)
        picture("welcome-waiting", .start)
        showAccess(true)
        picture("welcome-allowed", .start)
        show(Self.addedText(browser: "Brave Browser"), color: .secondaryLabelColor, in: browserStatus)
        picture("welcome-browser", .browser)
        showModel()
        picture("welcome-apple", .model)
        let long = Offer(server: Self.servers[0].address, name: "hf.co/bartowski/Qwen3-30B-A3B-Instruct-2507-GGUF:Q4_K_M")
        offers = [Offer(server: long.server, name: "qwen3:latest"), long]
        (chosen, wantsServer, appleReady, looking, answered) = (ProofConfig(server: long.server, model: long.name), true, true, false, true)
        showModel()
        picture("welcome-done", .model)
        (chosen, appleReady, answered, offers) = (ProofConfig(), false, false, [])
        showModel()
        picture("welcome-no-server", .model)
        return pictures
    }

    /// The width of the text inside a step card.
    private let textWidth: CGFloat = 420

    private func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .labelColor,
                       width: CGFloat? = nil) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = color
        field.preferredMaxLayoutWidth = width ?? textWidth
        return field
    }

    private func card(_ symbol: String, _ rows: [NSView]) -> NSView {
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        icon.contentTintColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .systemMint : .systemTeal
        }
        icon.widthAnchor.constraint(equalToConstant: 26).isActive = true
        let column = NSStackView(views: rows)
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 9
        column.widthAnchor.constraint(equalToConstant: textWidth).isActive = true
        column.setClippingResistancePriority(.required, for: .vertical)
        let line = NSStackView(views: [icon, column])
        line.orientation = .horizontal
        line.alignment = .top
        line.spacing = 12
        line.setClippingResistancePriority(.required, for: .vertical)
        line.translatesAutoresizingMaskIntoConstraints = false
        let card = Card()
        card.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            line.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            line.topAnchor.constraint(equalTo: card.topAnchor, constant: 15),
            line.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -15),
            column.bottomAnchor.constraint(equalTo: line.bottomAnchor)
        ])
        return card
    }

    private func status() -> NSTextField {
        let field = label("", size: 12, weight: .medium)
        field.isHidden = true
        return field
    }

    private func show(_ text: String, color: NSColor, in field: NSTextField) {
        field.stringValue = text
        field.textColor = color
        field.isHidden = text.isEmpty
    }

    /// One choice of the model step: a radio button, and below it the lines that belong to it.
    /// The lines start under the title of the radio button, not under its circle.
    private func choice(_ button: NSButton, _ lines: [NSView]) -> NSView {
        let below = NSStackView(views: lines)
        below.orientation = .vertical
        below.alignment = .leading
        below.spacing = 6
        below.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
        below.setClippingResistancePriority(.required, for: .vertical)
        let group = NSStackView(views: [button, below])
        group.orientation = .vertical
        group.alignment = .leading
        group.spacing = 3
        group.setClippingResistancePriority(.required, for: .vertical)
        return group
    }

    private func build() {
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
        let titles = NSStackView(views: [
            label("Welcome to Nib", size: 22, weight: .bold),
            label("Grammar and spelling suggestions that stay on your Mac.", size: 13, color: .secondaryLabelColor)
        ])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 2
        let header = NSStackView(views: [icon, titles])
        header.orientation = .horizontal
        header.spacing = 12

        tabs = NSSegmentedControl(labels: ["Get started", "Browser", "Model"], trackingMode: .selectOne,
                                  target: self, action: #selector(changePage))
        tabs.segmentDistribution = .fillEqually
        tabs.controlSize = .large
        tabs.setAccessibilityLabel("Setup guide")

        demoText = label("", size: 16)
        demoHint = label("", size: 12, color: .secondaryLabelColor)
        demoButton = NSButton(title: "", target: self, action: #selector(tryExample))
        let demoLine = NSStackView(views: [demoText, demoButton])
        demoLine.orientation = .horizontal
        demoLine.spacing = 14
        let demo = card("pencil.line", [label("Try a correction", size: 14, weight: .semibold), demoLine, demoHint])

        accessTitle = label("", size: 14, weight: .semibold)
        accessStatus = label("", size: 13, color: .secondaryLabelColor)
        accessButton = NSButton(title: "Open Accessibility Settings…", target: self, action: #selector(allow))
        accessButton.controlSize = .large
        accessButton.bezelColor = NSColor(srgbRed: 0.13, green: 0.38, blue: 0.29, alpha: 1)
        revealButton = NSButton(title: "Show Nib in Finder", target: self, action: #selector(revealApp))
        accessControls = NSStackView(views: [accessButton, revealButton])
        accessControls.orientation = .horizontal
        accessControls.spacing = 8
        let permission = card("hand.raised", [accessTitle, accessStatus, accessControls])
        let start = NSStackView(views: [demo, permission])
        start.orientation = .vertical
        start.spacing = 12

        let show = NSButton(title: "Show Extension Folder", target: self, action: #selector(showExtension))
        show.isHidden = extensionFolder == nil
        let connect = NSButton(title: "Add to Browser", target: self, action: #selector(connect))
        let actions = NSStackView(views: [connect, show])
        actions.orientation = .horizontal
        actions.spacing = 8
        browserStatus = status()
        let browser = card("globe", [
            label("Check text in your browser", size: 14, weight: .semibold),
            label("Optional for Chrome, Brave, Edge, Arc, Opera, Vivaldi and Chromium. The extension checks text on this Mac.",
                  size: 13, color: .secondaryLabelColor),
            label("1. Click Add to Browser to open Extensions and Finder.", size: 13),
            actions,
            label("2. Turn on Developer mode on the Extensions page.", size: 13),
            label("3. Drag the Nib Browser Extension folder from Finder onto the Extensions page.", size: 13),
            browserStatus
        ])

        // Two radio buttons with one action and one parent view would form a group by themselves.
        // Here each one has its own parent, so `showModel` sets both states.
        useApple = NSButton(radioButtonWithTitle: "Apple's on-device model", target: self, action: #selector(chooseModel(_:)))
        useServer = NSButton(radioButtonWithTitle: "Ollama or LM Studio on this Mac", target: self,
                             action: #selector(chooseModel(_:)))
        appleHint = label("", size: 12, color: .secondaryLabelColor, width: textWidth - 20)
        modelPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        modelPopup.target = self
        modelPopup.action = #selector(chooseModel(_:))
        // A model name can be very long. The button keeps its width and cuts the name.
        // The status line and the tooltip show the full name.
        modelPopup.widthAnchor.constraint(equalToConstant: 270).isActive = true
        modelPopup.setAccessibilityLabel("Model")
        lookButton = NSButton(title: "Look Again", target: self, action: #selector(lookAgain))
        serverControls = NSStackView(views: [modelPopup, lookButton])
        serverControls.orientation = .horizontal
        serverControls.spacing = 8
        modelNote = label("", size: 12, color: .systemOrange, width: textWidth - 20)
        modelNote.isHidden = true
        modelStatus = status()

        let model = card("cpu", [
            label("Sentence checks", size: 14, weight: .semibold),
            label("A model checks meaning and grammar in context. Spelling and basic grammar work without one.", size: 13, color: .secondaryLabelColor),
            choice(useApple, [appleHint]),
            choice(useServer, [label("Choose this if you already run a local model.", size: 12, color: .secondaryLabelColor),
                               serverControls, modelNote]),
            modelStatus
        ])
        pages = [start, browser, model]
        closeButton = NSButton(title: "Done", target: self, action: #selector(close))
        closeButton.controlSize = .large
        let foot = label("Nib stays in the menu bar. To return, click the nib icon\nand choose More → Setup Guide…",
                         size: 12, color: .secondaryLabelColor, width: 340)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let footer = NSStackView(views: [foot, spacer, closeButton])
        footer.orientation = .horizontal
        footer.alignment = .centerY

        let column = NSStackView(views: [header, tabs] + pages + [footer])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 15
        column.edgeInsets = NSEdgeInsets(top: 30, left: 22, bottom: 18, right: 22)
        column.setClippingResistancePriority(.required, for: .vertical)
        column.translatesAutoresizingMaskIntoConstraints = false

        let panel = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 530, height: 500),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        panel.title = "Welcome to Nib"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        let content = NSView()
        content.addSubview(column)
        var constraints = [
            column.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            column.topAnchor.constraint(equalTo: content.topAnchor),
            column.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 530)
        ]
        for view in [tabs!, start, browser, model, footer] {
            constraints.append(view.widthAnchor.constraint(equalTo: column.widthAnchor, constant: -44))
        }
        NSLayoutConstraint.activate(constraints)
        panel.contentView = content
        panel.setContentSize(content.fittingSize)
        window = panel
    }

    private func display(_ page: Page) {
        tabs.selectedSegment = page.rawValue
        for (index, view) in pages.enumerated() { view.isHidden = index != page.rawValue }
        let needsAccess = page == .start && trusted != true
        closeButton.title = needsAccess ? "Not now" : "Done"
        closeButton.keyEquivalent = needsAccess ? "" : "\r"
        accessButton.keyEquivalent = needsAccess ? "\r" : ""
        resize()
    }

    @objc private func changePage() {
        guard let page = Page(rawValue: tabs.selectedSegment) else { return }
        if page == .model { adoptSavedModel() }
        display(page)
        // The default model needs no confirmation. Only look for servers on request.
        if page == .model && wantsServer && !looking && !checking { lookForModels() }
    }

    static let example = "I recieved the report."

    private func showExample() {
        let source = Self.example
        let fix = ProofEngine.fallback(source) ?? source
        let edit = ProofEngine.wordEdit(from: source, to: fix)
        let text = corrected ? fix : source
        let range = (text as NSString).range(of: corrected ? edit.replacement : edit.original)
        let example = NSMutableAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.labelColor
        ])
        if range.location != NSNotFound {
            if corrected {
                example.addAttribute(.font, value: NSFont.systemFont(ofSize: 16, weight: .semibold), range: range)
            } else {
                example.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue,
                                       .underlineColor: NSColor.systemOrange], range: range)
            }
        }
        demoText.attributedStringValue = example
        demoButton.title = corrected ? "Try again" : "✓  " + edit.replacement
        demoButton.setAccessibilityLabel(corrected ? "Reset example" : "Apply correction " + edit.replacement)
        demoButton.keyEquivalent = corrected ? "" : "\r"
        demoButton.keyEquivalentModifierMask = [.control, .option]
        demoHint.stringValue = corrected ? "You applied the fix. You can ignore any suggestion."
            : "Click the suggestion or press Control–Option–Return."
    }

    @objc private func tryExample() {
        corrected.toggle()
        showExample()
        resize()
    }

    private func refresh() {
        let enabled = AXIsProcessTrusted()
        guard enabled != trusted else { return }
        showAccess(enabled)
        display(Page(rawValue: tabs.selectedSegment) ?? .start)
    }

    private func showAccess(_ enabled: Bool) {
        trusted = enabled
        accessTitle.stringValue = enabled ? "✓  Mac access is on" : "Use Nib in Mac apps"
        if enabled {
            accessStatus.stringValue = "In Notes, type “" + Self.example + "” Pause for a moment, then click the suggestion."
        } else if asked {
            accessStatus.stringValue = "Turn on Nib in Accessibility. If Nib is missing, click + and select Nib.app. This guide updates automatically."
        } else {
            accessStatus.stringValue = "Nib needs Accessibility to check text in other apps and apply the fixes you choose. Turn on Nib in System Settings."
        }
        revealButton.isHidden = !asked
        accessControls.isHidden = enabled
    }

    @objc private func allow() {
        asked = true
        showAccess(false)
        resize()
        askAccessibility?()
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    static func addedText(browser: String?) -> String {
        browser.map { "After you add the extension in " + $0 + ", open a website and click the Nib icon to check its status." }
            ?? "Open a supported browser once, then click Add to Browser again."
    }

    @objc private func connect() {
        defer { resize() }
        if let problem = connectBrowsers?() {
            show(problem, color: .systemRed, in: browserStatus)
            return
        }
        do {
            guard let folder = try BrowserExtension.prepare() else {
                show("This copy of Nib has no extension. Reinstall Nib and try again.", color: .systemRed, in: browserStatus)
                return
            }
            let browser = openExtensionsPage?()
            show(Self.addedText(browser: browser), color: browser == nil ? .systemOrange : .secondaryLabelColor, in: browserStatus)
            if browser != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
            }
        } catch {
            show("Could not copy the extension. " + error.localizedDescription, color: .systemRed, in: browserStatus)
        }
    }

    // MARK: The model step

    /// Takes over what is saved, for example after the user changed the model in Settings.
    private func adoptSavedModel(force: Bool = false) {
        let saved = ProofConfig.saved()
        appleReady = ModelChoice.appleAvailable
        // While a save runs, the saved value is the old one. The save sets `chosen` when it ends.
        guard !checking, force || saved.server != chosen.server || saved.model != chosen.model else {
            showModel()
            return
        }
        chosen = ProofConfig(server: saved.server, model: saved.model)
        wantsServer = chosen.localServer != nil
        picked = nil
        problem = nil
        showModel()
    }

    /// Asks the servers on this Mac for their models. The window stays usable in the meantime.
    private func lookForModels() {
        search += 1
        let run = search
        let revision = ModelChoice.revision
        looking = true
        showModel()
        resize()
        var places = WelcomeWindow.servers.map(\.address)
        // A model that was saved in Settings can come from another address on this Mac.
        let saved = Offer(server: chosen.server, name: chosen.model)
        if chosen.localServer != nil, !places.contains(where: { Offer(server: $0, name: "").sameServer(saved) }) {
            places.append(chosen.server)
        }
        Task { [weak self] in
            // All servers are asked at the same time. A server that is not there costs up to 3 seconds.
            let lists = await withTaskGroup(of: (Int, [String]?).self, returning: [[String]?].self) { group in
                for (index, place) in places.enumerated() {
                    group.addTask { (index, await LocalServer.models(at: place)) }
                }
                var lists = [[String]?](repeating: nil, count: places.count)
                for await (index, list) in group { lists[index] = list }
                return lists
            }
            guard let self, self.search == run else { return }
            self.looking = false
            self.answered = lists.contains { $0 != nil }
            self.offers = zip(places, lists).flatMap { place, list in (list ?? []).map { Offer(server: place, name: $0) } }
            self.showModel()
            self.resize()
            // The user chose a local server before one was found. The pop-up button now shows a model
            // as selected, so that model is saved.
            if self.wantsServer, self.chosen.localServer == nil, !self.offers.isEmpty, !self.checking {
                self.saveModel(searchRevision: revision)
            }
        }
    }

    /// Draws the model step from its state.
    private func showModel() {
        useApple.state = wantsServer ? .off : .on
        useServer.state = wantsServer ? .on : .off
        serverControls.isHidden = !wantsServer
        appleHint.stringValue = appleReady ? "Ready to use. No setup needed."
            : "Unavailable. Check Apple Intelligence in System Settings."
        appleHint.textColor = .secondaryLabelColor

        let saved = chosen.localServer == nil ? nil : Offer(server: chosen.server, name: chosen.model)
        listed = offers
        // The saved model stays in the list when its server does not answer.
        // Without it the button would show another model as if that one were chosen.
        if let saved, !listed.contains(where: saved.same) { listed.insert(saved, at: 0) }
        let several = offers.contains { !$0.sameServer(offers[0]) }
        // Built as a menu: `addItem(withTitle:)` of the button removes an item that has the same title.
        let menu = NSMenu()
        for offer in listed {
            let place = WelcomeWindow.servers.first { Offer(server: $0.address, name: "").sameServer(offer) }?.name
            menu.addItem(withTitle: offer.name + (several ? place.map { "  ·  " + $0 } ?? "" : ""), action: nil, keyEquivalent: "")
        }
        if listed.isEmpty { menu.addItem(withTitle: looking ? "Looking for models…" : "No models found", action: nil, keyEquivalent: "") }
        modelPopup.menu = menu
        let current = picked ?? saved
        modelPopup.selectItem(at: current.flatMap { listed.firstIndex(where: $0.same) } ?? 0)
        modelPopup.toolTip = modelPopup.titleOfSelectedItem
        modelPopup.isEnabled = !offers.isEmpty && !looking
        lookButton.isEnabled = !looking
        modelNote.stringValue = answered ? "Load a model in Ollama or LM Studio, then click Look Again."
            : "Start Ollama or LM Studio on this Mac, then click Look Again."
        modelNote.isHidden = !wantsServer || looking || !offers.isEmpty

        if checking {
            show("Checking…", color: .secondaryLabelColor, in: modelStatus)
        } else if let problem {
            show(problem, color: .systemRed, in: modelStatus)
        } else if let saved {
            if offers.contains(where: saved.same) {
                show("Nib uses " + saved.name, color: .labelColor, in: modelStatus)
            } else if looking {
                show("Looking for " + saved.name + "…", color: .secondaryLabelColor, in: modelStatus)
            } else {
                let fallback = appleReady ? "Nib can use Apple’s model." : "Basic checks still work."
                show("The saved model is unavailable. " + fallback, color: .secondaryLabelColor, in: modelStatus)
            }
        } else if wantsServer {
            show(appleReady ? "Nib still uses Apple’s model." : "Basic checks still work.", color: .secondaryLabelColor, in: modelStatus)
        } else {
            show(appleReady ? "Nib uses Apple’s on-device model." : "Nib uses spelling and basic grammar checks.",
                 color: .secondaryLabelColor, in: modelStatus)
        }
    }

    @objc private func chooseModel(_ sender: NSControl) {
        if sender === modelPopup {
            picked = listed.indices.contains(modelPopup.indexOfSelectedItem) ? listed[modelPopup.indexOfSelectedItem] : nil
            wantsServer = true
        } else {
            wantsServer = sender === useServer
            if wantsServer && !looking && !checking {
                problem = nil
                lookForModels()
                return
            }
        }
        saveModel()
    }

    @objc private func lookAgain() {
        appleReady = ModelChoice.appleAvailable
        problem = nil
        lookForModels()
    }

    /// Saves the choice at once, through the same check that Settings uses.
    private func saveModel(searchRevision: Int? = nil) {
        saving?.cancel()
        saving = nil
        checking = false
        problem = nil
        defer {
            showModel()
            resize()
        }
        guard wantsServer else {
            ModelChoice.useApple(then: onChange)
            chosen = ProofConfig()
            picked = nil
            return
        }
        // No model to save yet. When the search finds one, it calls this again.
        guard !looking, listed.indices.contains(modelPopup.indexOfSelectedItem) else { return }
        let offer = listed[modelPopup.indexOfSelectedItem]
        picked = offer   // the button keeps this model while the check runs
        checking = true
        saving = Task { [weak self] in
            let outcome = await ModelChoice.useServer(offer.server, model: offer.name, searchRevision: searchRevision,
                                                      then: { self?.onChange?() })
            // Cancelled: a newer choice of the user is in charge of the window now.
            guard let self, !Task.isCancelled else { return }
            self.checking = false
            switch outcome {
            case .saved:
                let saved = ProofConfig.saved()
                self.chosen = ProofConfig(server: saved.server, model: saved.model)
                self.picked = nil
            case .noServer:
                self.problem = "Not saved. The server does not answer now. Start it, then click Look Again."
            case .notOffered:
                self.problem = "Not saved. The server does not have this model now. Click Look Again."
            case .cancelled:
                self.adoptSavedModel(force: true)
            case .badAddress:
                self.problem = "Not saved. Choose the model in Settings."
            }
            self.showModel()
            self.resize()
        }
    }

    /// The window grows when a status line appears.
    private func resize() {
        guard let window, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let top = window.frame.maxY
        window.setContentSize(content.fittingSize)
        let visible = window.screen?.visibleFrame
        let y = visible.map { min($0.maxY, max(top, $0.minY + window.frame.height)) } ?? top
        window.setFrameTopLeftPoint(CGPoint(x: window.frame.minX, y: y))
    }

    @objc private func showExtension() {
        // Finder does not show a folder inside an app, so the user gets a copy in a normal folder.
        do {
            guard let folder = try BrowserExtension.prepare() else { return }
            NSWorkspace.shared.activateFileViewerSelecting([folder])
            show("The folder “Nib Browser Extension” is selected in Finder. Drag it onto the Extensions page.",
                 color: .secondaryLabelColor, in: browserStatus)
        } catch {
            show("Could not copy the extension: " + error.localizedDescription, color: .systemRed, in: browserStatus)
        }
        resize()
    }

    @objc private func close() { window?.close() }

    /// The user can come back from System Settings or from Nib Settings with another model or
    /// with Apple Intelligence turned on.
    func windowDidBecomeKey(_ notification: Notification) {
        refresh()
        if tabs.selectedSegment == Page.model.rawValue {
            adoptSavedModel()
            resize()
        }
    }

    func windowWillClose(_ notification: Notification) {
        search += 1
        looking = false
        if !checking {
            wantsServer = chosen.localServer != nil
            picked = nil
            problem = nil
        }
        timer?.invalidate()
        timer = nil
    }
}
