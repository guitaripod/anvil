import Foundation
import Testing
import UIKit
@testable import Anvil

/// Times the work each screen repeats, on a library far larger than a real one. Run in Release.
@Suite(.serialized) @MainActor
struct PerformanceTests {
    private static let count = 2000

    private static func payload(rid: Int, full: Bool, indices: some Sequence<Int>, speed: Int) throws -> Data {
        var torrents: [String: [String: Any]] = [:]
        for index in indices {
            var fields: [String: Any] = ["dlspeed": speed + index, "upspeed": speed, "progress": Double(index % 100) / 100]
            if full {
                fields.merge([
                    "name": "Synthetic torrent number \(index) 2160p remux collection", "size": 4_000_000_000 + index,
                    "state": ["downloading", "stalledUP", "stoppedDL", "uploading"][index % 4], "added_on": 1_700_000_000 + index,
                    "eta": 3600, "ratio": 1.5, "category": "cat\(index % 5)", "save_path": "/data", "magnet_uri": "magnet:?xt=urn:btih:\(index)",
                ]) { old, _ in old }
            }
            torrents[String(format: "%040d", index)] = fields
        }
        return try JSONSerialization.data(withJSONObject: [
            "rid": rid, "full_update": full, "torrents": torrents,
            "server_state": ["dl_info_speed": speed, "up_info_speed": speed, "free_space_on_disk": 1_000_000_000],
        ])
    }

    private func measure(_ label: String, runs: Int = 20, _ work: (Int) throws -> Void) rethrows {
        let clock = ContinuousClock()
        var times: [Duration] = []
        for run in 0..<runs {
            let start = clock.now
            try work(run)
            times.append(clock.now - start)
        }
        report(label, times)
    }

    /// Times a poll as the app runs it: the store changes and observation redraws whatever read it.
    private func measurePoll(_ label: String, _ change: (Int) throws -> Void, settle: () -> Void) async throws {
        let clock = ContinuousClock()
        var times: [Duration] = []
        for run in 0..<20 {
            let start = clock.now
            try change(run)
            for _ in 0..<5 { await Task.yield() }
            settle()
            times.append(clock.now - start)
        }
        report(label, times)
    }

    private func report(_ label: String, _ times: [Duration]) {
        let median = times.sorted()[times.count / 2]
        let milliseconds = Double(median.components.attoseconds) / 1e15 + Double(median.components.seconds) * 1000
        print("PERF \(label): \(String(format: "%.3f", milliseconds)) ms")
    }

    private func loadedStore() throws -> (TorrentStore, MaindataState) {
        let store = TorrentStore(api: APIClient(session: ServerSession(baseURL: URL(string: "http://127.0.0.1:1")!, username: "", password: "")))
        var state = MaindataState()
        store.apply(try state.merge(Self.payload(rid: 1, full: true, indices: 0..<Self.count, speed: 1000)))
        return (store, state)
    }

    private func host(_ controller: UIViewController) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 420, height: 912))
        window.rootViewController = UINavigationController(rootViewController: controller)
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    @Test func merging() throws {
        let full = try Self.payload(rid: 1, full: true, indices: 0..<Self.count, speed: 1000)
        try measure("merge full 2000", runs: 7) { _ in
            var state = MaindataState()
            _ = try state.merge(full)
        }
        var (_, state) = try loadedStore()
        let deltas = try (0..<20).map { try Self.payload(rid: $0 + 2, full: false, indices: 0..<40, speed: 2000 + $0) }
        try measure("merge delta 40") { _ = try state.merge(deltas[$0]) }
    }

    @Test func list() async throws {
        var (store, state) = try loadedStore()
        let controller = TorrentsViewController(store: store)
        let window = host(controller)
        controller.render()
        window.layoutIfNeeded()
        let quiet = try (0..<20).map { try Self.payload(rid: $0 + 2, full: false, indices: 0..<0, speed: 3000 + $0) }
        try await measurePoll("list poll, speeds only") { run in
            store.apply(try state.merge(quiet[run]))
        } settle: { window.layoutIfNeeded() }
        let busy = try (0..<20).map { try Self.payload(rid: $0 + 30, full: false, indices: 1960..<2000, speed: 4000 + $0) }
        try await measurePoll("list poll, 40 changed") { run in
            store.apply(try state.merge(busy[run]))
        } settle: { window.layoutIfNeeded() }
        window.isHidden = true
    }

    @Test func rows() throws {
        let (store, _) = try loadedStore()
        let torrents = Array(store.torrents.values.prefix(200))
        let view = TorrentRowContentView(configuration: TorrentRowConfiguration(torrent: torrents[0]))
        measure("row configure and size x200", runs: 7) { _ in
            for torrent in torrents {
                view.configuration = TorrentRowConfiguration(torrent: torrent)
                _ = view.systemLayoutSizeFitting(
                    CGSize(width: 420, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
                )
                view.layoutIfNeeded()
            }
        }
    }

    @Test func secondaryScreens() throws {
        var (store, state) = try loadedStore()
        let detail = TorrentDetailViewController(store: store, torrent: store.torrents[String(format: "%040d", 0)]!)
        var window = host(detail)
        let changes = try (0..<20).map { try Self.payload(rid: $0 + 2, full: false, indices: 0..<1, speed: 5000 + $0) }
        try measure("detail poll") { run in
            store.apply(try state.merge(changes[run]))
            detail.render()
            window.layoutIfNeeded()
        }
        window.isHidden = true
        let settings = SettingsViewController(store: store)
        window = host(settings)
        measure("settings poll") { _ in
            settings.render()
            window.layoutIfNeeded()
        }
        window.isHidden = true
        let files = (0..<1000).map { TorrentFile(index: $0, name: "Show/Season \($0 / 24)/Episode \($0).mkv", size: 1_000_000_000, progress: 0.5, priority: 1) }
        let list = TorrentFilesViewController(store: store, hash: "0")
        window = host(list)
        list.apply(files)
        measure("files poll, 1000 unchanged") { _ in
            list.apply(files)
            window.layoutIfNeeded()
        }
        window.isHidden = true
    }
}
