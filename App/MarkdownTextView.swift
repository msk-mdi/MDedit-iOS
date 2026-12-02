import UIKit

/// The editor's text view: TextKit 1, over `MarkdownLayoutManager`, with the
/// AppKit-style calls the shared editing code makes.
final class MarkdownTextView: UITextView {
    /// Set while a command replaces text, so the editor does not take the
    /// replacement for typing to pair or continue.
    private(set) var isReplacingAsCommand = false

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        textContainer?.textView = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // AppKit's names, which the shared code calls. Kept out of Objective-C:
    // there they would be the `selectedRange` property's own accessors,
    // and call themselves.
    @nonobjc func selectedRange() -> NSRange { selectedRange }

    @nonobjc func setSelectedRange(_ range: NSRange) {
        let length = textStorage.length
        let location = min(max(0, range.location), length)
        selectedRange = NSRange(location: location, length: min(range.length, length - location))
    }

    func hasMarkedText() -> Bool { markedTextRange != nil }

    /// Several carets are a Mac feature; on iOS there is one.
    var hasMultipleTargets: Bool { false }

    /// Replaces a range as AppKit's `insertText(_:replacementRange:)` does:
    /// undoable, and leaving the caret after the new text.
    ///
    /// Straight into the storage: the typing helpers run from the delegate's
    /// `shouldChangeTextIn`, in the middle of the keyboard's own edit, and a
    /// replacement made through `UITextInput` there is dropped.
    func insertText(_ text: String, replacementRange range: NSRange) {
        replaceCharacters(in: range, with: text)
        setSelectedRange(NSRange(location: range.location + (text as NSString).length, length: 0))
    }

    /// Replaces text as one undo step named for a command.
    @discardableResult
    func replaceAsUndoStep(_ range: NSRange, with replacement: String, actionName: String?) -> Bool {
        guard range.location >= 0, NSMaxRange(range) <= textStorage.length else { return false }
        undoManager?.beginUndoGrouping()
        replaceCharacters(in: range, with: replacement)
        undoManager?.endUndoGrouping()
        if let actionName { undoManager?.setActionName(actionName) }
        return true
    }

    /// Edits the storage, telling the keyboard (so its suggestions follow)
    /// and the undo manager, which puts the old text back and its selection.
    private func replaceCharacters(in range: NSRange, with text: String) {
        guard range.location >= 0, NSMaxRange(range) <= textStorage.length else { return }
        let old = textStorage.attributedSubstring(from: range).string
        let selection = selectedRange
        isReplacingAsCommand = true
        defer { isReplacingAsCommand = false }
        inputDelegate?.textWillChange(self)
        textStorage.replaceCharacters(in: range, with: text)
        inputDelegate?.textDidChange(self)
        let inserted = NSRange(location: range.location, length: (text as NSString).length)
        undoManager?.registerUndo(withTarget: self) { view in
            view.replaceCharacters(in: inserted, with: old)
            view.setSelectedRange(selection)
            view.delegate?.textViewDidChange?(view)
        }
    }

    func textRange(for range: NSRange) -> UITextRange? {
        guard range.location >= 0, NSMaxRange(range) <= textStorage.length,
              let start = position(from: beginningOfDocument, offset: range.location),
              let end = position(from: start, offset: range.length)
        else { return nil }
        return textRange(from: start, to: end)
    }

    // MARK: - Standard formatting keys

    /// ⌘B and ⌘I from the system's own commands, as markdown.
    var onToggleInline: ((String) -> Void)?

    override func toggleBoldface(_ sender: Any?) { onToggleInline?("**") }
    override func toggleItalics(_ sender: Any?) { onToggleInline?("*") }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        switch action {
        case #selector(toggleBoldface(_:)), #selector(toggleItalics(_:)):
            return isEditable && onToggleInline != nil
        default:
            return super.canPerformAction(action, withSender: sender)
        }
    }
}
