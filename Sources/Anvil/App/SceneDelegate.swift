import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var store: TorrentStore?
    private var waiting: IncomingTorrent?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.tintColor = Theme.accent
        self.window = window
        accept(connectionOptions.urlContexts)
        showRoot()
        window.makeKeyAndVisible()
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        accept(contexts)
        presentWaiting()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        presentWaiting()
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        store?.refreshSoon()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        store?.stop()
    }

    func signOut() {
        AppLogger.info("Signed out", .lifecycle)
        store?.stop()
        store = nil
        ServerBootstrap.clear()
        showSetup(connectsAutomatically: false)
    }

    private func showRoot(_ verified: ServerSession? = nil) {
        guard let session = verified ?? ServerBootstrap.session() else { return showSetup(connectsAutomatically: true) }
        let store = TorrentStore(api: APIClient(session: session))
        self.store = store
        store.start()
        let navigation = UINavigationController(rootViewController: TorrentsViewController(store: store))
        navigation.navigationBar.prefersLargeTitles = true
        setRoot(navigation)
    }

    private func showSetup(connectsAutomatically: Bool) {
        let setup = ServerSetupViewController(connectsAutomatically: connectsAutomatically)
        setup.onConnected = { [weak self] session in
            self?.showRoot(session)
            self?.presentWaiting()
        }
        setRoot(setup)
    }

    private func setRoot(_ controller: UIViewController) {
        guard let window else { return }
        let replace = { window.rootViewController = controller }
        guard window.rootViewController != nil else { return replace() }
        window.rootViewController?.dismiss(animated: false)
        UIView.transition(with: window, duration: 0.25, options: .transitionCrossDissolve, animations: replace)
    }

    private func accept(_ contexts: Set<UIOpenURLContext>) {
        guard !contexts.isEmpty else { return }
        let incoming = IncomingTorrent(urls: contexts.map(\.url))
        guard !incoming.isEmpty else { return }
        waiting = IncomingTorrent(merging: waiting, incoming)
    }

    /// Opens the add sheet with what another app handed over, once there is a server to send it to.
    private func presentWaiting() {
        guard let incoming = waiting,
              let navigation = window?.rootViewController as? UINavigationController,
              let torrents = navigation.viewControllers.first as? TorrentsViewController,
              window?.windowScene?.activationState == .foregroundActive
        else { return }
        waiting = nil
        if let sheet = navigation.presentedViewController as? UINavigationController,
           let add = sheet.viewControllers.first as? AddTorrentViewController {
            add.accept(incoming)
        } else if navigation.presentedViewController != nil {
            navigation.dismiss(animated: true) { torrents.showAdd(incoming) }
        } else {
            torrents.showAdd(incoming)
        }
    }
}
