import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    private var browser: DocumentBrowserViewController? {
        window?.rootViewController as? DocumentBrowserViewController
    }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = DocumentBrowserViewController()
        window.makeKeyAndVisible()
        self.window = window
        if let context = connectionOptions.urlContexts.first {
            open(context)
        }
        #if DEBUG
        // `-MdEditOpen <path>` opens a file at launch, for trying the editor
        // in the simulator without going through the browser.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-MdEditOpen"), index + 1 < arguments.count {
            let url = URL(fileURLWithPath: arguments[index + 1])
            DispatchQueue.main.async { [weak self] in self?.browser?.presentDocument(at: url) }
        }
        #endif
    }

    /// A file opened from Files or shared from another app.
    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        if let context = contexts.first { open(context) }
    }

    private func open(_ context: UIOpenURLContext) {
        let url = context.url
        guard url.isFileURL else { return }
        if context.options.openInPlace {
            browser?.presentDocument(at: url)
            return
        }
        browser?.revealDocument(at: url, importIfNeeded: true) { [weak self] revealed, error in
            if let revealed {
                self?.browser?.presentDocument(at: revealed)
            } else if let error {
                self?.browser?.show(error)
            }
        }
    }
}
