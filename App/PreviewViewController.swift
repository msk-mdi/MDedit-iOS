import MarkdownKit
import UIKit
import WebKit

/// The document rendered as a page, as Export as HTML writes it, with
/// sharing as HTML or PDF and printing.
final class PreviewViewController: UIViewController, WKNavigationDelegate {
    private let markdown: String
    private let documentTitle: String
    private let baseURL: URL
    private let webView: WKWebView

    init(markdown: String, title: String, baseURL: URL) {
        self.markdown = markdown
        documentTitle = title
        self.baseURL = baseURL
        let configuration = WKWebViewConfiguration()
        configuration.dataDetectorTypes = []
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        webView.navigationDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = .clear
        view.addSubview(webView)
        webView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        let share = UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), menu: UIMenu(children: [
            UIAction(title: String(localized: "Share as HTML"), image: UIImage(systemName: "chevron.left.forwardslash.chevron.right")) { [weak self] _ in
                self?.shareHTML()
            },
            UIAction(title: String(localized: "Share as PDF"), image: UIImage(systemName: "doc")) { [weak self] _ in
                self?.sharePDF()
            },
            UIAction(title: String(localized: "Print"), image: UIImage(systemName: "printer")) { [weak self] _ in
                self?.printPage()
            },
        ]))
        share.accessibilityLabel = String(localized: "Share")
        navigationItem.rightBarButtonItem = share
        webView.loadHTMLString(html(), baseURL: nil)
    }

    /// The page, with local images written in, since the web view may not
    /// read files beside the document.
    private func html() -> String {
        var options = ExportOptions.load()
        options.embedImages = true
        return Exporter.html(markdown: markdown, title: documentTitle, baseURL: baseURL, options: options)
    }

    /// Links leave the preview for the browser; the page itself stays put.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.navigationType == .linkActivated, let url = action.request.url else { return .allow }
        if url.fragment != nil, url.scheme == "about" { return .allow }
        if LinkPolicy.action(forScheme: url.scheme ?? "") == .open {
            await UIApplication.shared.open(url)
        }
        return .cancel
    }

    private var exportFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Export", isDirectory: true)
    }

    private func write(_ data: Data, extension pathExtension: String) -> URL? {
        let folder = exportFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let name = documentTitle.isEmpty ? String(localized: "Untitled") : documentTitle
        let url = folder.appendingPathComponent(name).appendingPathExtension(pathExtension)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url)
            return url
        } catch {
            show(error)
            return nil
        }
    }

    private func share(_ url: URL) {
        let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        share.popoverPresentationController?.sourceItem = navigationItem.rightBarButtonItem
        present(share, animated: true)
    }

    private func shareHTML() {
        if let url = write(Data(html().utf8), extension: "html") { share(url) }
    }

    private func sharePDF() {
        webView.createPDF { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success(data):
                if let url = write(data, extension: "pdf") { share(url) }
            case let .failure(error):
                show(error)
            }
        }
    }

    private func printPage() {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.jobName = documentTitle
        info.outputType = .general
        controller.printInfo = info
        controller.printFormatter = webView.viewPrintFormatter()
        controller.present(animated: true)
    }

    private func show(_ error: Error) {
        let alert = UIAlertController(title: String(localized: "The export failed."), message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
        present(alert, animated: true)
    }
}
