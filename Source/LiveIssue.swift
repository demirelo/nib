import ApplicationServices
import Foundation

/// The focused editor at one moment.
struct Field {
    let pid: pid_t
    let element: AXUIElement
    let text: String
    let caret: Int
    func sameText(_ other: Field) -> Bool {
        pid == other.pid && CFEqual(element, other.element) && text == other.text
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
