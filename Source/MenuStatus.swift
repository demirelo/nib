import AppKit

/// The menu needs a short next step. Technical details belong in Diagnose Front App.
enum MenuStatus: Equatable {
    case noApp, browser, excluded, permission, disabled, battery, paused, notEnabled
    case privateField, idle, ready, selection, limited, checking, suggestions(Int)

    var detail: String {
        switch self {
        case .noApp: "Open an app to start writing."
        case .browser: "Manage checks in the Nib extension."
        case .excluded: "Nib never reads this app."
        case .permission: "Allow access to check text in Mac apps."
        case .disabled: "Live checks are off in Settings."
        case .battery: "Checks paused on battery power."
        case .paused: "Checks paused in this app."
        case .notEnabled: "Checks are off in this app."
        case .privateField: "Nib skips private fields."
        case .idle: "Click a text field or open the editor."
        case .ready: "Start typing to check your text."
        case .selection: "Choose a tool for the selected text."
        case .limited: "Select a passage to proofread."
        case .checking: "Checking as you type"
        case .suggestions(let count): count == 1 ? "1 suggestion" : "\(count) suggestions"
        }
    }

    var tint: NSColor {
        switch self {
        case .checking, .suggestions, .ready: .systemGreen
        case .paused, .disabled, .battery, .permission, .notEnabled: .systemOrange
        case .privateField, .excluded, .noApp: .secondaryLabelColor
        default: .systemBlue
        }
    }

    /// Offer a specific action only when an app preference can change the outcome.
    func toggleTitle(for name: String) -> String? {
        let app = name.count <= 24 ? name : "This App"
        switch self {
        case .noApp, .browser, .excluded, .permission, .disabled, .battery: return nil
        case .paused: return "Resume in " + app
        case .notEnabled: return "Enable in " + app
        default: return "Pause in " + app
        }
    }
}

/// A native menu view keeps the status readable without making a label look like a disabled command.
@MainActor
final class MenuHeader: NSView {
    private let icon = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let dot = NSImageView(image: NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)!)

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 312, height: 54))
        icon.frame = NSRect(x: 12, y: 9, width: 36, height: 36)
        icon.imageScaling = .scaleProportionallyUpOrDown
        nameLabel.frame = NSRect(x: 56, y: 27, width: 244, height: 19)
        nameLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        dot.frame = NSRect(x: 58, y: 13, width: 8, height: 8)
        detailLabel.frame = NSRect(x: 70, y: 8, width: 236, height: 17)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .labelColor
        detailLabel.alphaValue = 0.82
        for field in [nameLabel, detailLabel] {
            field.lineBreakMode = .byTruncatingTail
            field.autoresizingMask = [.width]
        }
        for view in [icon, nameLabel, dot, detailLabel] { addSubview(view) }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { nil }

    func show(name: String, icon: NSImage?, status: MenuStatus) {
        self.icon.image = icon ?? NSApp.applicationIconImage
        nameLabel.stringValue = name
        detailLabel.stringValue = status.detail
        dot.contentTintColor = status.tint
        setAccessibilityLabel(name + ". " + status.detail)
    }
}

extension NSMenuItem {
    @discardableResult
    func symbol(_ name: String) -> NSMenuItem {
        image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        if #available(macOS 27, *) {
            #if compiler(>=6.4)
            preferredImageVisibility = .visible
            #else
            // The macOS 26 SDK lacks the declaration. On 27, the public .visible value is 1.
            setValue(1, forKey: "preferredImageVisibility")
            #endif
        }
        return self
    }
}
