import Foundation

/// What one poll changed.
struct SyncDelta: Sendable {
    let isFull: Bool
    let updated: [Torrent]
    let removed: [String]
    let server: ServerState
    let categories: [String]
}

/// Keeps the raw `sync/maindata` state so each poll transfers only what changed since the last one.
actor MaindataSync {
    private let api: APIClient
    private var state = MaindataState()

    init(api: APIClient) {
        self.api = api
    }

    func next() async throws -> SyncDelta {
        let data = try await api.send(.maindata(rid: state.rid))
        return try state.merge(data)
    }

    func reset() {
        state = MaindataState()
    }
}

struct MaindataState {
    private(set) var rid = 0
    private var torrents: [String: [String: Any]] = [:]
    private var server: [String: Any] = [:]
    private var categories: Set<String> = []

    /// Folds one response into the held state and returns the torrents it touched.
    mutating func merge(_ data: Data) throws -> SyncDelta {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nextRid = root["rid"] as? Int
        else { throw APIError.unreadableResponse }
        rid = nextRid

        let isFull = root["full_update"] as? Bool ?? false
        if isFull {
            torrents = [:]
            server = [:]
            categories = []
        }

        var updated: [Torrent] = []
        for (hash, patch) in root["torrents"] as? [String: [String: Any]] ?? [:] {
            var raw = torrents[hash] ?? ["hash": hash]
            raw.merge(patch) { _, new in new }
            torrents[hash] = raw
            if let torrent = Self.torrent(from: raw) { updated.append(torrent) }
        }

        let removed = root["torrents_removed"] as? [String] ?? []
        for hash in removed { torrents[hash] = nil }

        server.merge(root["server_state"] as? [String: Any] ?? [:]) { _, new in new }
        categories.formUnion((root["categories"] as? [String: Any])?.keys.map { $0 } ?? [])
        categories.subtract(root["categories_removed"] as? [String] ?? [])

        return SyncDelta(
            isFull: isFull,
            updated: updated,
            removed: removed,
            server: ServerState(raw: server),
            categories: categories.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        )
    }

    private static func torrent(from raw: [String: Any]) -> Torrent? {
        do {
            let data = try JSONSerialization.data(withJSONObject: raw)
            return try JSONDecoder().decode(Torrent.self, from: data)
        } catch {
            AppLogger.error("Skipping unreadable torrent: \(error)", .sync)
            return nil
        }
    }
}
