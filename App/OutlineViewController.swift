import MarkdownKit
import UIKit

/// The document's headings; choosing one goes to it.
final class OutlineViewController: UITableViewController {
    private let headings: [Heading]
    private let onChoose: (Heading) -> Void

    init(headings: [Heading], onChoose: @escaping (Heading) -> Void) {
        self.headings = headings
        self.onChoose = onChoose
        super.init(style: .insetGrouped)
        title = String(localized: "Outline")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "heading")
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        if headings.isEmpty {
            var empty = UIContentUnavailableConfiguration.empty()
            empty.text = String(localized: "No Headings")
            empty.secondaryText = String(localized: "Lines starting with # appear here.")
            contentUnavailableConfiguration = empty
        }
        preferredContentSize = CGSize(width: 320, height: min(560, 60 + CGFloat(headings.count) * 44))
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        headings.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "heading", for: indexPath)
        let heading = headings[indexPath.row]
        let top = headings.map(\.level).min() ?? 1
        var content = cell.defaultContentConfiguration()
        content.text = heading.title.isEmpty ? String(localized: "Untitled") : heading.title
        content.textProperties.font = .preferredFont(forTextStyle: heading.level == top ? .headline : .body)
        content.directionalLayoutMargins.leading += CGFloat(heading.level - top) * 16
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let heading = headings[indexPath.row]
        dismiss(animated: true) { [onChoose] in onChoose(heading) }
    }
}
