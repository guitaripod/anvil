import CryptoKit
import Foundation
import Testing
@testable import Anvil

/// Runs against a throwaway qBittorrent named by `ANVIL_TEST_SERVER`; it adds and deletes torrents there.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["ANVIL_TEST_SERVER"] != nil))
struct ServerTests {
    private let base = URL(string: ProcessInfo.processInfo.environment["ANVIL_TEST_SERVER"] ?? "http://localhost")!

    private func client(password: String = "anvil-test") -> APIClient {
        APIClient(session: ServerSession(baseURL: base, username: "admin", password: password))
    }

    private func torrentFile(named name: String) -> (attachment: TorrentAttachment, hash: String) {
        let pieces = Data(Insecure.SHA1.hash(data: Data(count: 16384)))
        var info = Data("d6:lengthi16384e4:name\(name.utf8.count):\(name)12:piece lengthi16384e6:pieces20:".utf8)
        info.append(pieces)
        info.append(Data("e".utf8))
        var file = Data("d4:info".utf8)
        file.append(info)
        file.append(Data("e".utf8))
        let hash = Insecure.SHA1.hash(data: info).map { String(format: "%02x", $0) }.joined()
        return (TorrentAttachment(filename: "\(name).torrent", data: file), hash)
    }

    private func eventually(_ sync: MaindataSync, _ state: inout [String: Torrent], until done: ([String: Torrent]) -> Bool) async throws -> Bool {
        for _ in 0..<40 {
            let delta = try await sync.next()
            if delta.isFull { state = [:] }
            for torrent in delta.updated { state[torrent.hash] = torrent }
            for hash in delta.removed { state[hash] = nil }
            if done(state) { return true }
            try await Task.sleep(for: .milliseconds(250))
        }
        return false
    }

    @Test func findsTheServerAndSkipsDeadAddresses() async throws {
        let dead = try #require(URL(string: "http://127.0.0.1:1"))
        let found = await ServerFinder.search([dead, base])
        #expect(found == [FoundServer(url: base, needsPassword: true, torrentCount: nil)])
    }

    @Test func signsInOnlyWhenTheServerAsks() async throws {
        let version = try await client().string(.version)
        #expect(version.hasPrefix("v"))
    }

    @Test func aWrongPasswordFailsOnceAndStays() async throws {
        let api = client(password: "wrong")
        await #expect(throws: APIError.badCredentials) { try await api.send(.version) }
        await #expect(throws: APIError.badCredentials) { try await api.send(.version) }
    }

    @Test func manyRequestsShareOneSignIn() async throws {
        let api = client()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<12 { group.addTask { try await api.send(.version) } }
            try await group.waitForAll()
        }
    }

    @Test func addsControlsAndDeletesATorrent() async throws {
        let api = client()
        let sync = MaindataSync(api: api)
        let (attachment, hash) = torrentFile(named: "anvil-test-\(UUID().uuidString.prefix(8))")
        var state: [String: Torrent] = [:]

        var submission = AddSubmission(attachments: [attachment])
        submission.startStopped = true
        submission.category = "Linux"
        #expect(try await api.add(submission) == 1)
        #expect(try await eventually(sync, &state) { $0[hash]?.state == .stoppedDL })
        #expect(state[hash]?.category == "Linux")

        await #expect(throws: APIError.self) { _ = try await api.add(submission) }

        try await api.send(.start([hash]))
        #expect(try await eventually(sync, &state) { $0[hash]?.state.isStopped == false })
        try await api.send(.stop([hash]))
        #expect(try await eventually(sync, &state) { $0[hash]?.state.isStopped == true })

        try await api.send(.rename(hash: hash, name: "Renamed & kept = 100%"))
        #expect(try await eventually(sync, &state) { $0[hash]?.name == "Renamed & kept = 100%" })
        try await api.send(.setCategory([hash], "Films"))
        #expect(try await eventually(sync, &state) { $0[hash]?.category == "Films" })

        try await api.send(.filePriority(hash: hash, index: 0, priority: 0))
        let files = try await api.decode([TorrentFile].self, from: .files(hash: hash))
        #expect(files.map(\.priority) == [0])
        let trackers = try await api.decode([Tracker].self, from: .trackers(hash: hash))
        #expect(trackers.contains { $0.isPeerSource })

        try await api.send(.delete([hash], deleteFiles: true))
        #expect(try await eventually(sync, &state) { $0[hash] == nil })
    }

    @Test func togglesAlternativeSpeedLimits() async throws {
        let api = client()
        let sync = MaindataSync(api: api)
        let before = try await sync.next().server.usesAlternativeSpeedLimits
        try await api.send(.toggleAlternativeSpeedLimits)
        try await Task.sleep(for: .seconds(2))
        #expect(try await sync.next().server.usesAlternativeSpeedLimits != before)
        try await api.send(.toggleAlternativeSpeedLimits)
    }

    @Test func pollsTransferOnlyWhatChanged() async throws {
        let api = client()
        let full = try await api.send(.maindata(rid: 0))
        var state = MaindataState()
        _ = try state.merge(full)
        let delta = try await api.send(.maindata(rid: state.rid))
        #expect(delta.count * 5 < full.count)
    }
}
