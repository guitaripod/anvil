import Foundation
import Observation

/// The one source of torrent state for every screen, fed by a single polling loop.
@MainActor @Observable
final class TorrentStore {
    enum Connection: Equatable {
        case connecting
        case online
        case offline(String)
        case signedOut(String)
    }

    private(set) var torrents: [String: Torrent] = [:]
    private(set) var server = ServerState()
    private(set) var categories: [String] = []
    private(set) var connection = Connection.connecting
    private(set) var hasLoaded = false

    @ObservationIgnored let api: APIClient
    @ObservationIgnored private let sync: MaindataSync
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var pause: Task<Void, Never>?
    @ObservationIgnored private var refreshRequested = false

    private static let interval = Duration.seconds(2)

    init(api: APIClient) {
        self.api = api
        sync = MaindataSync(api: api)
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                refreshRequested = false
                let keepPolling = await poll()
                guard keepPolling, !Task.isCancelled else { return }
                if !refreshRequested { await wait() }
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
        pause?.cancel()
    }

    /// Polls again right away instead of waiting out the interval.
    func refreshSoon() {
        refreshRequested = true
        pause?.cancel()
        start()
    }

    /// Runs one command on the server and then fetches its effect.
    func perform(_ request: QBitRequest) async throws {
        try await api.send(request)
        AppLogger.info("Ran \(request.path)", .actions)
        refreshSoon()
    }

    func add(_ submission: AddSubmission) async throws -> Int {
        let count = try await api.add(submission)
        AppLogger.info("Added \(count) torrents", .actions)
        refreshSoon()
        return count
    }

    func delete(_ hashes: [String], deleteFiles: Bool) async throws {
        try await perform(.delete(hashes, deleteFiles: deleteFiles))
        for hash in hashes { torrents[hash] = nil }
    }

    private func wait() async {
        let sleeper = Task { _ = try? await Task.sleep(for: Self.interval) }
        pause = sleeper
        await sleeper.value
    }

    /// Returns false when polling must end because the server rejected the sign-in.
    private func poll() async -> Bool {
        do {
            let delta = try await sync.next()
            apply(delta)
            return true
        } catch is CancellationError {
            return true
        } catch let error as APIError where error == .badCredentials || error == .banned {
            AppLogger.error("Polling stopped: \(error.localizedDescription)", .sync)
            connection = .signedOut(error.localizedDescription)
            loop = nil
            return false
        } catch {
            if connection != .offline(error.localizedDescription) {
                AppLogger.error("Poll failed: \(error.localizedDescription)", .sync)
                connection = .offline(error.localizedDescription)
            }
            await sync.reset()
            return true
        }
    }

    private func apply(_ delta: SyncDelta) {
        if delta.isFull {
            torrents = Dictionary(delta.updated.map { ($0.hash, $0) }, uniquingKeysWith: { _, new in new })
        } else if !delta.updated.isEmpty || !delta.removed.isEmpty {
            var next = torrents
            for torrent in delta.updated { next[torrent.hash] = torrent }
            for hash in delta.removed { next[hash] = nil }
            torrents = next
        }
        if server != delta.server { server = delta.server }
        if categories != delta.categories { categories = delta.categories }
        if connection != .online {
            connection = .online
            AppLogger.info("Online with \(torrents.count) torrents", .sync)
        }
        if !hasLoaded { hasLoaded = true }
    }
}
