import UIKit
import UniformTypeIdentifiers

/// The app's home: Files' browser, where documents are opened and made.
final class DocumentBrowserViewController: UIDocumentBrowserViewController, @MainActor UIDocumentBrowserViewControllerDelegate {
    init() {
        super.init(forOpening: [.markdown, .plainText, .text, .json, .xml, .yaml, .sourceCode, .propertyList])
        delegate = self
        allowsDocumentCreation = true
        allowsPickingMultipleItems = false
        shouldShowFileExtensions = true
        localizedCreateDocumentActionTitle = String(localized: "New Document")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - UIDocumentBrowserViewControllerDelegate

    func documentBrowser(
        _ controller: UIDocumentBrowserViewController,
        didRequestDocumentCreationWithHandler importHandler: @escaping (URL?, ImportMode) -> Void
    ) {
        // An empty markdown file in a private folder, which the browser
        // moves to wherever is being browsed.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = folder.appendingPathComponent(String(localized: "Untitled") + ".md")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data().write(to: url)
            importHandler(url, .move)
        } catch {
            importHandler(nil, .none)
            show(error)
        }
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentsAt documentURLs: [URL]) {
        guard let url = documentURLs.first else { return }
        presentDocument(at: url)
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didImportDocumentAt sourceURL: URL, toDestinationURL destinationURL: URL) {
        presentDocument(at: destinationURL)
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, failedToImportDocumentAt documentURL: URL, error: Error?) {
        if let error { show(error) }
    }

    // MARK: - Opening

    func presentDocument(at url: URL) {
        // One document at a time per window; another opens in its place.
        if let presented = presentedViewController {
            presented.dismiss(animated: false)
        }
        let file = MarkdownFile(fileURL: url)
        Task {
            guard await file.open() else {
                show(CocoaError(.fileReadUnknown, userInfo: [NSURLErrorKey: url]))
                return
            }
            let editor = EditorViewController(file: file)
            let navigation = UINavigationController(rootViewController: editor)
            navigation.modalPresentationStyle = .fullScreen
            present(navigation, animated: true)
        }
    }

    func show(_ error: Error) {
        let alert = UIAlertController(
            title: String(localized: "The document could not be opened."),
            message: error.localizedDescription,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
        (presentedViewController ?? self).present(alert, animated: true)
    }
}
