import UIKit

/// The editor's commands, as menus: in the menu bar and ⌘-hold overlay on
/// iPad, in the navigation bar's menu and the keyboard's toolbar everywhere.
/// Each targets `EditorViewController` through the responder chain.
@MainActor
enum EditorCommands {
    @MainActor
    struct Command {
        var title: String
        var image: String
        var action: Selector
        var input: String?
        var modifiers: UIKeyModifierFlags = .command
        var argument: Int?

        func keyCommand() -> UIKeyCommand {
            let command = UIKeyCommand(
                title: title, image: UIImage(systemName: image), action: action,
                input: input ?? "", modifierFlags: modifiers,
                propertyList: argument.map { $0 as NSNumber }
            )
            command.wantsPriorityOverSystemBehavior = true
            return command
        }

        func action(target: EditorViewController) -> UIAction {
            UIAction(title: title, image: UIImage(systemName: image)) { [weak target] _ in
                target?.perform(command: self)
            }
        }
    }

    static let bold = Command(title: String(localized: "Bold"), image: "bold", action: #selector(EditorViewController.formatBold(_:)), input: "b")
    static let italic = Command(title: String(localized: "Italic"), image: "italic", action: #selector(EditorViewController.formatItalic(_:)), input: "i")
    static let strikethrough = Command(
        title: String(localized: "Strikethrough"), image: "strikethrough",
        action: #selector(EditorViewController.formatStrikethrough(_:)), input: "x", modifiers: [.command, .shift]
    )
    static let inlineCode = Command(
        title: String(localized: "Inline Code"), image: "chevron.left.forwardslash.chevron.right",
        action: #selector(EditorViewController.formatInlineCode(_:)), input: "e"
    )
    static let link = Command(title: String(localized: "Link"), image: "link", action: #selector(EditorViewController.formatLink(_:)), input: "k")

    static func heading(_ level: Int) -> Command {
        Command(
            title: String(localized: "Heading \(level)"), image: "\(level).square",
            action: #selector(EditorViewController.formatHeading(_:)), input: "\(level)", argument: level
        )
    }

    static let paragraph = Command(
        title: String(localized: "Paragraph"), image: "text.alignleft",
        action: #selector(EditorViewController.formatHeading(_:)), input: "0", argument: 0
    )
    static let bulletList = Command(
        title: String(localized: "Bulleted List"), image: "list.bullet",
        action: #selector(EditorViewController.formatBulletList(_:)), input: "8", modifiers: [.command, .shift]
    )
    static let numberedList = Command(
        title: String(localized: "Numbered List"), image: "list.number",
        action: #selector(EditorViewController.formatNumberedList(_:)), input: "7", modifiers: [.command, .shift]
    )
    static let taskList = Command(
        title: String(localized: "Task List"), image: "checklist",
        action: #selector(EditorViewController.formatTaskList(_:)), input: "9", modifiers: [.command, .shift]
    )
    static let quote = Command(
        title: String(localized: "Quote"), image: "text.quote",
        action: #selector(EditorViewController.formatQuote(_:)), input: "'", modifiers: [.command, .shift]
    )
    static let codeBlock = Command(
        title: String(localized: "Code Block"), image: "curlybraces",
        action: #selector(EditorViewController.formatCodeBlock(_:)), input: "c", modifiers: [.command, .alternate]
    )
    static let table = Command(
        title: String(localized: "Table"), image: "tablecells",
        action: #selector(EditorViewController.insertTable(_:)), input: "t", modifiers: [.command, .alternate]
    )
    static let sourceMode = Command(
        title: String(localized: "Show Markdown"), image: "number",
        action: #selector(EditorViewController.toggleSourceMode(_:)), input: "m", modifiers: [.command, .shift]
    )
    static let preview = Command(
        title: String(localized: "Preview"), image: "doc.richtext",
        action: #selector(EditorViewController.showPreview(_:)), input: "p", modifiers: [.command, .alternate]
    )
    static let outline = Command(
        title: String(localized: "Outline"), image: "list.bullet.indent",
        action: #selector(EditorViewController.showOutline(_:)), input: "o", modifiers: [.command, .shift]
    )

    static let inline: [Command] = [bold, italic, strikethrough, inlineCode, link]
    static let headings: [Command] = (1...6).map { heading($0) } + [paragraph]
    static let blocks: [Command] = [bulletList, numberedList, taskList, quote, codeBlock, table]

    // MARK: - Menu bar

    static func formatMenu() -> UIMenu {
        UIMenu(title: String(localized: "Format"), identifier: UIMenu.Identifier("com.mdedit.format"), children: [
            UIMenu(options: .displayInline, children: inline.map { $0.keyCommand() }),
            UIMenu(title: String(localized: "Heading"), image: UIImage(systemName: "textformat.size"), children: headings.map { $0.keyCommand() }),
            UIMenu(options: .displayInline, children: blocks.map { $0.keyCommand() }),
        ])
    }

    static func viewMenu() -> UIMenu {
        UIMenu(options: .displayInline, children: [sourceMode, preview, outline].map { $0.keyCommand() })
    }
}
