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
            (allowNormalizedSpaces ? Self.sameEditorText(text, other.text) : text.utf16.elementsEqual(other.text.utf16))
    }
    /// Whether the next batch edit still has a valid target.
    func allowsBatchEdit(_ draft: Draft, focused: Field?) -> Bool {
        guard let focused, sameText(focused, allowNormalizedSpaces: true), draft.pid == pid, CFEqual(draft.element, element),
              NSMaxRange(draft.range) <= text.utf16.count else { return false }
        return Self.sameEditorText((focused.text as NSString).substring(with: draft.range), draft.text)
    }
    func same(_ other: Field) -> Bool { sameText(other) && caret == other.caret }
}

/// The sentences of the last field, so a caret move does not split the same text again.
/// It keeps no field. The owner of the last field reports every change of that field.
struct RetainedSentences {
    typealias Sentence = (range: NSRange, text: String, before: String?)
    private(set) var list: [Sentence]?

    /// Keeps the list only for exactly the same UTF-16 text in the same element of the same app.
    mutating func fieldChanged(from old: Field?, to new: Field?) {
        guard list != nil else { return }
        if let old, let new, new.sameText(old) { return }
        list = nil
    }

    mutating func removeAll() { list = nil }

    /// The kept sentences. If there are none, the result of `split`, which is then kept.
    mutating func sentences(split: () -> [Sentence]) -> [Sentence] {
        if let list { return list }
        let fresh = split()
        list = fresh
        return fresh
    }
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

    /// Word and sentence replacement must produce the same UTF-16 positions. A model can
    /// change an accent from two code units to one outside the words that look different.
    var attempts: [(range: NSRange, old: String, new: String)] {
        let whole = (range: draft.range, old: draft.text, new: fix)
        let edit = ProofEngine.edit(from: draft.text, to: fix)
        let result = (draft.text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        guard result.utf16.elementsEqual(fix.utf16) else { return [whole] }
        let small = NSRange(location: draft.range.location + edit.range.location, length: edit.range.length)
        return [(small, edit.original, edit.replacement), whole]
    }

    /// Keep the insertion point with the same text when a sentence has several changes.
    func mappedCaret(_ caret: Int) -> Int {
        let start = draft.range.location
        if caret <= start { return caret }
        if caret >= NSMaxRange(draft.range) { return caret + fix.utf16.count - draft.range.length }

        // AX uses UTF-16 offsets. Match whole characters so the result cannot split an emoji.
        let position = (draft.text as NSString).substring(to: caret - start).count
        let edits = Array(fix).difference(from: Array(draft.text))
        var removed = IndexSet()
        for case let .remove(offset, _, _) in edits.removals { removed.insert(offset) }
        var target = position - removed.count(in: 0..<position)
        // Stay before a word replaced on the right. Otherwise follow inserted text, such as a comma.
        let beforeReplacement = removed.contains(position) && !removed.contains(position - 1)
        for case let .insert(offset, _, _) in edits.insertions {
            if offset < target || (offset == target && !beforeReplacement) { target += 1 }
        }
        return start + fix.prefix(target).utf16.count
    }
}
