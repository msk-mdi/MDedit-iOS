import MarkdownKit
import UIKit
import UniformTypeIdentifiers

/// One entry in the menu that typing `/` opens: a block to turn the line
/// into, one to insert, or an inline style to type in.
struct SlashCommand: Equatable {
    enum Action: Equatable {
        case heading(Int)
        case bulletList, numberedList, taskList, quote
        case codeBlock, mermaid, mathBlock, table, divider
        case link, image, footnote, tableOfContents
        /// An empty pair of delimiters, with the caret between them.
        case inline(String)
        case textColor(TextColor), highlightColor(TextColor)
    }

    let action: Action
    let title: String
    /// Other words that find it.
    let keywords: [String]
    let symbol: String
    /// The markdown it writes, shown beside the title.
    let hint: String
    /// A colour for the symbol, for the colour commands.
    var tint: NSColor?

    private static var imageTitle: String { String(localized: "Image") }

    /// Every command, in menu order. Math is left out when it is turned off.
    static func all(extensions: SyntaxExtensions) -> [SlashCommand] {
        var commands = [
            SlashCommand(action: .heading(1), title: String(localized: "Heading 1"), keywords: ["h1", "title"], symbol: "1.square", hint: "#"),
            SlashCommand(action: .heading(2), title: String(localized: "Heading 2"), keywords: ["h2", "subtitle"], symbol: "2.square", hint: "##"),
            SlashCommand(action: .heading(3), title: String(localized: "Heading 3"), keywords: ["h3"], symbol: "3.square", hint: "###"),
            SlashCommand(action: .bulletList, title: String(localized: "Bulleted List"), keywords: ["ul", "unordered", "bullet"], symbol: "list.bullet", hint: "-"),
            SlashCommand(action: .numberedList, title: String(localized: "Numbered List"), keywords: ["ol", "ordered"], symbol: "list.number", hint: "1."),
            SlashCommand(action: .taskList, title: String(localized: "Task List"), keywords: ["todo", "checkbox", "checklist"], symbol: "checklist", hint: "- [ ]"),
            SlashCommand(action: .quote, title: String(localized: "Blockquote"), keywords: ["quote"], symbol: "text.quote", hint: ">"),
            SlashCommand(action: .codeBlock, title: String(localized: "Code Block"), keywords: ["code", "fence", "pre"], symbol: "chevron.left.forwardslash.chevron.right", hint: "```"),
            SlashCommand(action: .table, title: String(localized: "Table"), keywords: ["grid"], symbol: "tablecells", hint: "| |"),
            SlashCommand(action: .divider, title: String(localized: "Divider"), keywords: ["hr", "horizontal rule", "line", "separator"], symbol: "minus", hint: "---"),
            SlashCommand(action: .inline("**"), title: String(localized: "Bold"), keywords: ["strong"], symbol: "bold", hint: "**"),
            SlashCommand(action: .inline("*"), title: String(localized: "Italic"), keywords: ["emphasis", "em"], symbol: "italic", hint: "*"),
            SlashCommand(action: .inline("***"), title: String(localized: "Bold Italic"), keywords: ["strong emphasis"], symbol: "bold.italic.underline", hint: "***"),
            SlashCommand(action: .inline("~~"), title: String(localized: "Strikethrough"), keywords: ["strike", "delete", "del"], symbol: "strikethrough", hint: "~~"),
            SlashCommand(action: .inline("=="), title: String(localized: "Highlight"), keywords: ["mark", "marker"], symbol: "highlighter", hint: "=="),
            SlashCommand(action: .inline("`"), title: String(localized: "Inline Code"), keywords: ["monospace"], symbol: "curlybraces", hint: "`"),
            SlashCommand(action: .inline("$"), title: String(localized: "Inline Math"), keywords: ["equation", "latex", "tex"], symbol: "x.squareroot", hint: "$"),
            SlashCommand(action: .inline("~"), title: String(localized: "Subscript"), keywords: ["sub"], symbol: "textformat.subscript", hint: "~"),
            SlashCommand(action: .inline("^"), title: String(localized: "Superscript"), keywords: ["sup", "power"], symbol: "textformat.superscript", hint: "^"),
            SlashCommand(action: .link, title: String(localized: "Link"), keywords: ["url"], symbol: "link", hint: "[]()"),
            SlashCommand(action: .image, title: Self.imageTitle, keywords: ["picture", "photo", "img"], symbol: "photo", hint: "![]()"),
            SlashCommand(action: .mathBlock, title: String(localized: "Math Block"), keywords: ["equation", "latex", "tex", "katex"], symbol: "function", hint: "$$"),
            SlashCommand(action: .mermaid, title: String(localized: "Mermaid Diagram"), keywords: ["diagram", "chart", "flowchart", "graph"], symbol: "point.3.connected.trianglepath.dotted", hint: "```mermaid"),
            SlashCommand(action: .footnote, title: String(localized: "Footnote"), keywords: ["note", "reference"], symbol: "text.append", hint: "[^1]"),
            SlashCommand(action: .tableOfContents, title: String(localized: "Table of Contents"), keywords: ["toc", "outline"], symbol: "list.bullet.indent", hint: "toc"),
        ]
        for level in 4...6 {
            commands.append(SlashCommand(
                action: .heading(level), title: String(localized: "Heading \(level)"), keywords: ["h\(level)"],
                symbol: "\(level).square", hint: String(repeating: "#", count: level)
            ))
        }
        for color in TextColor.allCases {
            commands.append(SlashCommand(
                action: .textColor(color), title: String(localized: "\(color.title) Text"),
                keywords: ["color", "colour", "couleur", "text color", "font color", color.keyword],
                symbol: "paintbrush.pointed.fill", hint: "<span>", tint: color.textColor
            ))
        }
        for color in TextColor.allCases {
            commands.append(SlashCommand(
                action: .highlightColor(color), title: String(localized: "\(color.title) Highlight"),
                keywords: ["highlight", "background", "color", "colour", "couleur", "surligner", "surlignage", color.keyword],
                symbol: "highlighter", hint: "<mark>", tint: color.textColor
            ))
        }
        if !extensions.contains(.math) { commands.removeAll { $0.action == .mathBlock || $0.action == .inline("$") } }
        if !extensions.contains(.highlight) { commands.removeAll { $0.action == .inline("==") } }
        if !extensions.contains(.scripts) { commands.removeAll { $0.action == .inline("~") || $0.action == .inline("^") } }
        return commands
    }

    /// How well what was typed after the `/` matches: 0 when it starts the
    /// title, 1 when it starts one of its words, 2 for a keyword, nil for none.
    func rank(_ query: String) -> Int? {
        let query = query.lowercased()
        guard !query.isEmpty else { return 0 }
        let title = title.lowercased()
        if title.hasPrefix(query) || title.replacingOccurrences(of: " ", with: "").hasPrefix(query) { return 0 }
        if title.split(separator: " ").contains(where: { $0.hasPrefix(query) }) { return 1 }
        if keywords.contains(where: { $0.hasPrefix(query) }) { return 2 }
        return nil
    }

    /// The commands a query finds, best first, in menu order within a rank.
    static func matching(_ query: String, extensions: SyntaxExtensions) -> [SlashCommand] {
        all(extensions: extensions).enumerated()
            .compactMap { index, command in command.rank(query).map { (rank: $0, index: index, command: command) } }
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
            .map(\.command)
    }
}

// MARK: - The editor's side

extension EditorViewController {
    /// A `/` opens the menu where a word could start: at the start of a
    /// line or after a space, and never in code.
    func canStartSlashCommand(at location: Int) -> Bool {
        let text = storage.text
        if location > 0 {
            guard let previous = Unicode.Scalar(text.character(at: location - 1)),
                  CharacterSet.whitespacesAndNewlines.contains(previous) else { return false }
        }
        let line = storage.line(at: location)
        if storage.structure.info(forLine: line)?.kind.isCode ?? false { return false }
        if location > 0, storage.attribute(.mdInlineCode, at: location - 1, effectiveRange: nil) != nil { return false }
        return true
    }

    /// What follows the `/` up to the caret, while it still reads as a
    /// command being typed: a few short words, with the caret at their end.
    private func slashQuery(from start: Int) -> String? {
        let text = storage.text
        let selection = textView.selectedRange()
        guard selection.length == 0, !textView.hasMultipleTargets,
              start < text.length, text.character(at: start) == 0x2F,
              selection.location > start, selection.location - start <= 32
        else { return nil }
        let query = text.substring(with: NSRange(location: start + 1, length: selection.location - start - 1))
        // Spaces may follow, as in "heading 1": a space that matches nothing
        // only hides the menu, so deleting it shows it again. A space right
        // after the `/`, a tab, or a line break was prose.
        guard query.first?.isWhitespace != true,
              !query.contains(where: { ($0.isWhitespace && $0 != " ") || $0.isNewline || $0 == "/" })
        else { return nil }
        return query
    }

    /// Opens, narrows or closes the menu after an edit, once the text and
    /// the caret are both final.
    func slashMenuTextDidChange() {
        if let pending = slashMenu.pendingStart {
            slashMenu.pendingStart = nil
            slashMenu.start = pending
        }
        guard let start = slashMenu.start else { return }
        guard let query = slashQuery(from: start) else { return slashMenu.close() }
        // With nothing matching, the menu hides but waits: Backspace may
        // bring the query back to something it knows.
        let matches = SlashCommand.matching(query, extensions: storage.extensions)
        slashMenu.caret = textView.selectedRange().location
        slashMenu.update(matches, at: slashAnchor(start), in: textView.window)
    }

    /// Closes the menu when the caret goes anywhere typing did not put it:
    /// an arrow key, a click, a selection.
    ///
    /// Checked once the event is over, not as the selection changes: an
    /// edit moves the selection on its way, as Backspace selects the
    /// character it then deletes.
    func slashMenuSelectionDidChange() {
        guard slashMenu.isActive || slashMenu.pendingStart != nil else { return }
        RunLoop.main.perform { [weak self] in
            MainActor.assumeIsolated { self?.checkSlashMenuCaret() }
        }
    }

    private func checkSlashMenuCaret() {
        // A `/` whose edit never landed opens nothing.
        slashMenu.pendingStart = nil
        guard slashMenu.isActive else { return }
        if textView.selectedRange() != NSRange(location: slashMenu.caret, length: 0) || textView.hasMultipleTargets {
            slashMenu.close()
        }
    }

    /// Keeps the menu by its `/` as the text scrolls.
    func slashMenuDidScroll() {
        guard let start = slashMenu.start, let window = textView.window, let anchor = slashAnchor(start) else { return }
        slashMenu.move(to: anchor, in: window)
    }

    /// The `/` on screen: in screen coordinates on the Mac, in the window's
    /// on iOS.
    private func slashAnchor(_ start: Int) -> NSRect? {
        guard textView.window != nil, start <= storage.length else { return nil }
        guard let position = textView.position(from: textView.beginningOfDocument, offset: start) else { return nil }
        return textView.convert(textView.caretRect(for: position), to: nil)
    }

    /// The arrows, Return, Tab and Escape, while the menu shows.
    func handleSlashMenuKey(_ selector: Selector) -> Bool {
        guard slashMenu.isShowing || (slashMenu.isActive && !slashMenu.commands.isEmpty) else { return false }
        switch selector {
        case #selector(NSResponder.moveUp(_:)): slashMenu.moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)): slashMenu.moveSelection(by: 1)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)): slashMenu.chooseSelection()
        // Escape closes the menu and leaves what was typed.
        case #selector(NSResponder.cancelOperation(_:)): slashMenu.close()
        default: return false
        }
        return true
    }

    /// Removes the typed `/command`, then does what it names. In the app both
    /// fall in the same event, so they undo together.
    func runSlashCommand(_ command: SlashCommand) {
        guard let start = slashMenu.start else { return }
        let caret = textView.selectedRange().location
        slashMenu.close()
        guard caret >= start,
              textView.replaceAsUndoStep(NSRange(location: start, length: caret - start), with: "", actionName: nil)
        else { return }
        textView.setSelectedRange(NSRange(location: start, length: 0))

        switch command.action {
        case let .heading(level):
            keepingCaretFromLineEnd { setHeading(level: level) }
        case .bulletList, .numberedList, .taskList:
            let ordered = command.action == .numberedList
            let task = command.action == .taskList
            // Toggling would take the marker off a line that has it already.
            if case let .listItem(isOrdered, taskState) = caretLineInfo?.kind,
               isOrdered == ordered, (taskState != nil) == task { return }
            keepingCaretFromLineEnd { toggleList(ordered: ordered, task: task) }
        case .quote:
            if (caretLineInfo?.quoteDepth ?? 0) > 0 { return }
            keepingCaretFromLineEnd { toggleQuote() }
        case .codeBlock:
            insertBlock("```\n\n```", caret: 4, actionName: String(localized: "Code Block"))
        case .mermaid:
            insertBlock("```mermaid\n\n```", caret: 11, actionName: String(localized: "Mermaid Diagram"))
        case .mathBlock:
            insertBlock("$$\n\n$$", caret: 3, actionName: String(localized: "Math Block"))
        case .divider:
            insertBlock("---\n", caret: 4, actionName: String(localized: "Divider"))
        case .table:
            table.insertTable()
        case .tableOfContents:
            insertTableOfContents()
        case .link:
            insertEmptyLink()
        case .image:
            insertEmptyImage()
        case .footnote:
            insertFootnote()
        case let .textColor(color):
            applyColor(color, to: .text, coloringWord: false)
        case let .highlightColor(color):
            applyColor(color, to: .highlight, coloringWord: false)
        case let .inline(delimiter):
            let caret = NSRange(location: start, length: 0)
            let inside = NSRange(location: start + delimiter.utf16.count, length: 0)
            replace(caret, with: delimiter + delimiter, select: inside, actionName: command.title)
        }
    }

    private var caretLineInfo: LineInfo? {
        storage.structure.info(forLine: storage.line(at: textView.selectedRange().location))
    }

    /// Runs a command that rewrites the caret's line, then puts the caret as
    /// far from the end of the line as it was, past any marker it added.
    private func keepingCaretFromLineEnd(_ body: () -> Void) {
        let caret = textView.selectedRange().location
        let line = storage.line(at: caret)
        let fromEnd = NSMaxRange(storage.structure.index.contentRange(ofLine: line, in: storage.text)) - caret
        body()
        let content = storage.structure.index.contentRange(ofLine: line, in: storage.text)
        textView.setSelectedRange(NSRange(location: max(content.location, NSMaxRange(content) - fromEnd), length: 0))
    }

    /// Puts a block on the caret's line when it is empty, or after it, with
    /// blank lines around it so it does not join the text beside it.
    func insertBlock(_ block: String, caret offset: Int, actionName: String) {
        let text = storage.text
        let line = storage.line(at: textView.selectedRange().location)
        let lineRange = storage.structure.index.contentRange(ofLine: line, in: text)
        let info = storage.structure.info(forLine: line)
        // An empty list item or quote counts as empty: the block replaces it.
        let isEmpty = text.substring(with: lineRange).trimmingCharacters(in: .whitespaces).isEmpty
            || (info.map { $0.kind != .blank && $0.contentStart >= lineRange.length } ?? false)

        let replaceRange = isEmpty ? lineRange : NSRange(location: NSMaxRange(lineRange), length: 0)
        var prefix = isEmpty ? "" : "\n\n"
        if isEmpty, line > 0, storage.structure.info(forLine: line - 1)?.kind != .blank {
            prefix = "\n"
        }
        let followsText = NSMaxRange(lineRange) < text.length
            && storage.structure.info(forLine: line + 1).map { $0.kind != .blank } ?? false
        let replacement = prefix + block + (followsText ? "\n" : "")
        replace(
            replaceRange,
            with: replacement,
            select: NSRange(location: replaceRange.location + (prefix as NSString).length + offset, length: 0),
            actionName: actionName
        )
    }

    /// `[]()` with the caret on the text, and the clipboard's URL, if it
    /// holds one, already in place.
    private func insertEmptyLink() {
        let location = textView.selectedRange().location
        let clipboard = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let destination = looksLikeURL(clipboard) ? clipboard : ""
        replace(
            NSRange(location: location, length: 0),
            with: "[](\(destination))",
            select: NSRange(location: location + 1, length: 0),
            actionName: String(localized: "Link")
        )
    }

    /// `![]()` with the caret on the description. An app on iOS can reach
    /// only the document itself in its folder, not images picked beside it.
    private func insertEmptyImage() {
        let location = textView.selectedRange().location
        replace(
            NSRange(location: location, length: 0),
            with: "![]()",
            select: NSRange(location: location + 2, length: 0),
            actionName: String(localized: "Insert Image")
        )
    }

    /// `[^n]` at the caret, with the lowest number not yet used, and its
    /// definition started at the end of the document, where the caret goes.
    func insertFootnote() {
        let text = storage.string
        let used = Set(text.matches(of: /\[\^(\d+)\]/).compactMap { Int($0.output.1) })
        let number = (1...).first { !used.contains($0) }!
        let reference = "[^\(number)]"
        let location = textView.selectedRange().location
        guard textView.replaceAsUndoStep(NSRange(location: location, length: 0), with: reference, actionName: String(localized: "Footnote")) else { return }

        let updated = storage.string
        let separator = updated.isEmpty || updated.hasSuffix("\n\n") ? "" : updated.hasSuffix("\n") ? "\n" : "\n\n"
        let definition = separator + "\(reference): "
        let end = (updated as NSString).length
        replace(
            NSRange(location: end, length: 0),
            with: definition,
            select: NSRange(location: end + (definition as NSString).length, length: 0),
            actionName: String(localized: "Footnote")
        )
        textView.scrollRangeToVisible(textView.selectedRange())
    }
}
