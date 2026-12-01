import ApplicationServices
import Foundation

/// The focused editor at one moment.
struct Field {
    let pid: pid_t
    let element: AXUIElement
    var text: String
    let caret: Int
    static func sameEditorText(_ lhs: String, _ rhs: String) -> Bool {
        // Compare the same UTF-16 units used for AX ranges. Some editors display spaces as NBSP.
        lhs.utf16.elementsEqual(rhs.utf16) { a, b in
            a == b || (a == 32 && b == 160) || (a == 160 && b == 32)
        }
    }
    func sameText(_ other: Field, allowNormalizedSpaces: Bool = false) -> Bool {
        pid == other.pid && CFEqual(element, other.element) &&
            (allowNormalizedSpaces ? Self.sameEditorText(text, other.text) : text == other.text)
    }
    /// Whether the next batch edit still has a valid target.
    func allowsBatchEdit(_ draft: Draft, focused: Field?) -> Bool {
        guard let focused, sameText(focused, allowNormalizedSpaces: true), draft.pid == pid, CFEqual(draft.element, element),
              NSMaxRange(draft.range) <= text.utf16.count else { return false }
        return Self.sameEditorText((focused.text as NSString).substring(with: draft.range), draft.text)
    }
    func same(_ other: Field) -> Bool { sameText(other) && caret == other.caret }
}

/// One sentence of a field that has a suggested fix.
struct Draft: Equatable {
    let pid: pid_t
    let element: AXUIElement
    let range: NSRange
    let text: String
    let atCaret: Bool

    static func == (lhs: Draft, rhs: Draft) -> Bool {
        lhs.range == rhs.range && lhs.atCaret == rhs.atCaret && lhs.pid == rhs.pid &&
            lhs.text == rhs.text && CFEqual(lhs.element, rhs.element)
    }

    /// Checks the target again when the user accepts a live fix.
    func matches(_ field: Field) -> Bool {
        field.pid == pid && CFEqual(field.element, element) &&
            NSMaxRange(range) <= field.text.utf16.count &&
            (!atCaret || (range.location...NSMaxRange(range)).contains(field.caret)) &&
            (field.text as NSString).substring(with: range) == text
    }
}

/// A sentence with a correction that waits for the user.
struct Issue: Equatable {
    let draft: Draft
    let fix: String
    /// True for a style suggestion on a sentence that has no error.
    var suggestion = false
}
