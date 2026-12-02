import UIKit

/// The list of commands that typing `/` opens, under the `/`. As on the Mac
/// it never takes the keyboard: the editor keeps typing the query, and hands
/// over Return, Tab and, from a hardware keyboard, the arrows and Escape.
/// A tap on a row chooses it.
@MainActor
final class SlashMenu: NSObject {
    var onChoose: ((SlashCommand) -> Void)?

    /// Where the `/` is, while the menu is open.
    var start: Int?
    /// Where a `/` is being typed, until the edit lands and the menu opens.
    var pendingStart: Int?
    /// Where typing left the caret. Moving it anywhere else closes the menu.
    var caret = 0
    private(set) var commands: [SlashCommand] = []
    private(set) var selectedIndex = 0

    var isActive: Bool { start != nil }
    var isShowing: Bool { !container.isHidden && container.superview != nil }

    /// The view the menu floats in: the editor's.
    weak var host: UIView?

    private static let rowHeight: CGFloat = 44
    private static let maxWidth: CGFloat = 320
    private static let margin: CGFloat = 6

    private let container = UIView()
    private let table = UITableView(frame: .zero, style: .plain)
    private var height: CGFloat = 0

    override init() {
        super.init()
        container.isHidden = true
        container.layer.shadowColor = UIColor.black.cgColor
        container.layer.shadowOpacity = 0.18
        container.layer.shadowRadius = 16
        container.layer.shadowOffset = CGSize(width: 0, height: 6)

        let background = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
        background.layer.cornerRadius = 14
        background.layer.cornerCurve = .continuous
        background.clipsToBounds = true
        background.frame = container.bounds
        background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(background)

        table.backgroundColor = .clear
        table.rowHeight = Self.rowHeight
        table.separatorStyle = .none
        table.contentInset = UIEdgeInsets(top: Self.margin, left: 0, bottom: Self.margin, right: 0)
        table.register(UITableViewCell.self, forCellReuseIdentifier: "command")
        table.dataSource = self
        table.delegate = self
        table.accessibilityLabel = String(localized: "Insert")
        table.frame = background.contentView.bounds
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        background.contentView.addSubview(table)
    }

    /// Shows these commands by the `/`, a rectangle in the window, keeping
    /// the chosen one when it is still listed.
    func update(_ commands: [SlashCommand], at anchor: CGRect?, in window: UIWindow?) {
        let chosen = self.commands.indices.contains(selectedIndex) ? self.commands[selectedIndex] : nil
        self.commands = commands
        selectedIndex = chosen.flatMap { commands.firstIndex(of: $0) } ?? 0
        table.reloadData()
        selectRow()

        guard !commands.isEmpty else { return hide() }
        guard let window, let anchor, let host else { return }
        if container.superview !== host { host.addSubview(container) }
        place(at: anchor, in: window)
        guard container.isHidden else { return }
        container.isHidden = false
        // Opening, the menu fades up out of the line rather than popping in.
        if Motion.isEnabled {
            container.alpha = 0
            container.transform = CGAffineTransform(translationX: 0, y: -4)
            UIView.animate(withDuration: Motion.quick, delay: 0, options: [.allowUserInteraction]) {
                self.container.alpha = 1
                self.container.transform = .identity
            }
        } else {
            container.alpha = 1
        }
    }

    /// Keeps the menu by the `/` as the text scrolls.
    func move(to anchor: CGRect, in window: UIWindow) {
        guard isShowing else { return }
        place(at: anchor, in: window)
    }

    /// Under the line when it fits above the keyboard, else over it; as tall
    /// as the room allows, up to a handful of rows.
    private func place(at anchor: CGRect, in window: UIWindow) {
        guard let host else { return }
        let line = host.convert(anchor, from: window)
        let bounds = host.bounds.inset(by: host.safeAreaInsets)
        let bottom = min(bounds.maxY, host.keyboardLayoutGuide.layoutFrame.minY) - 8
        let top = bounds.minY + 8
        let wanted = CGFloat(min(commands.count, 6)) * Self.rowHeight + 2 * Self.margin
        let below = bottom - (line.maxY + 4)
        let above = (line.minY - 4) - top
        let fitsBelow = below >= min(wanted, 3 * Self.rowHeight) || below >= above
        height = max(Self.rowHeight + 2 * Self.margin, min(wanted, fitsBelow ? below : above))
        let width = min(Self.maxWidth, bounds.width - 16)
        let x = min(max(line.minX - 12, bounds.minX + 8), bounds.maxX - 8 - width)
        let y = fitsBelow ? line.maxY + 4 : line.minY - 4 - height
        container.transform = .identity
        container.frame = CGRect(x: x, y: y, width: width, height: height)
        container.layer.shadowPath = UIBezierPath(roundedRect: container.bounds, cornerRadius: 14).cgPath
        table.isScrollEnabled = wanted > height
    }

    func close() {
        start = nil
        pendingStart = nil
        commands = []
        selectedIndex = 0
        table.reloadData()
        hide()
    }

    private func hide() {
        container.isHidden = true
        container.removeFromSuperview()
    }

    func moveSelection(by delta: Int) {
        guard !commands.isEmpty else { return }
        // Wraps around, as menus do.
        selectedIndex = (selectedIndex + delta + commands.count) % commands.count
        selectRow()
        UIAccessibility.post(notification: .announcement, argument: commands[selectedIndex].title)
    }

    func chooseSelection() {
        guard commands.indices.contains(selectedIndex) else { return }
        onChoose?(commands[selectedIndex])
    }

    private func selectRow() {
        guard commands.indices.contains(selectedIndex) else { return }
        let path = IndexPath(row: selectedIndex, section: 0)
        table.selectRow(at: path, animated: false, scrollPosition: .none)
        table.scrollToRow(at: path, at: .none, animated: false)
    }
}

extension SlashMenu: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        commands.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "command", for: indexPath)
        let command = commands[indexPath.row]
        var content = UIListContentConfiguration.valueCell()
        content.text = command.title
        content.textProperties.font = .preferredFont(forTextStyle: .body)
        content.textProperties.numberOfLines = 1
        content.secondaryText = command.hint
        content.secondaryTextProperties.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        content.secondaryTextProperties.color = .secondaryLabel
        content.image = UIImage(systemName: command.symbol)
        content.imageProperties.tintColor = command.tint ?? .secondaryLabel
        content.imageProperties.reservedLayoutSize = CGSize(width: 26, height: 26)
        content.imageToTextPadding = 12
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        // The chosen row is a soft rounded wash, as on the Mac.
        var selected = UIBackgroundConfiguration.listCell()
        selected.backgroundColor = UIColor.label.withAlphaComponent(0.08)
        selected.cornerRadius = 8
        selected.backgroundInsets = NSDirectionalEdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 6)
        cell.configurationUpdateHandler = { cell, state in
            var background = selected
            if !(state.isSelected || state.isHighlighted) { background.backgroundColor = .clear }
            cell.backgroundConfiguration = background
        }
        cell.accessibilityLabel = command.title
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        selectedIndex = indexPath.row
        chooseSelection()
    }
}
