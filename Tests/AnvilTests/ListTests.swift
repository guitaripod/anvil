import Foundation
import Testing
import UIKit
@testable import Anvil

@MainActor
struct ListTests {
    private func rows(in view: UIView) -> [TorrentRowContentView] {
        view.subviews.flatMap { ($0 as? TorrentRowContentView).map { [$0] } ?? rows(in: $0) }
    }

    @Test func aPollRedrawsTheRowsOnScreen() async throws {
        let store = TorrentStore(api: APIClient(session: ServerSession(baseURL: URL(string: "http://127.0.0.1:1")!, username: "", password: "")))
        var state = MaindataState()
        store.apply(try state.merge(Data(#"{"rid":1,"full_update":true,"torrents":{"aa":{"name":"One","state":"downloading","progress":0.25,"size":100}}}"#.utf8)))
        let controller = TorrentsViewController(store: store)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 912))
        window.rootViewController = UINavigationController(rootViewController: controller)
        window.isHidden = false
        window.layoutIfNeeded()
        #expect(rows(in: controller.view).first?.accessibilityLabel?.contains("25.0%") == true)

        store.apply(try state.merge(Data(#"{"rid":2,"torrents":{"aa":{"progress":0.5}}}"#.utf8)))
        for _ in 0..<5 { await Task.yield() }
        window.layoutIfNeeded()
        #expect(rows(in: controller.view).first?.accessibilityLabel?.contains("50.0%") == true)
        window.isHidden = true
    }
}
