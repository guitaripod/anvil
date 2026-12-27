import Foundation
import Testing
@testable import Anvil

struct InputTests {
    @Test(arguments: [
        ("192.168.1.5:8080", "http://192.168.1.5:8080"),
        ("  https://box.example/qbt/  ", "https://box.example/qbt"),
        ("arch:8090", "http://arch:8090"),
    ])
    func readsTypedAddresses(input: String, expected: String) {
        #expect(ServerBootstrap.address(from: input)?.absoluteString == expected)
    }

    @Test(arguments: ["", "   ", "ftp://box", "http://"])
    func refusesWhatIsNotAnAddress(input: String) {
        #expect(ServerBootstrap.address(from: input) == nil)
    }

    @Test func keepsMagnetLinksWholeInAFormBody() {
        let magnet = "magnet:?xt=urn:btih:abc&dn=A+B%20C&tr=udp://t:1"
        let body = FormEncoding.urlEncoded([("urls", magnet)])
        #expect(!body.dropFirst("urls=".count).contains("&"))
        #expect(body.dropFirst("urls=".count).removingPercentEncoding == magnet)
    }

    @Test func asksForStoppedAddsTheWayQBittorrentFiveReadsThem() {
        let fields = Dictionary(uniqueKeysWithValues: AddSubmission(links: ["magnet:?x"], startStopped: true).fields)
        #expect(fields["stopped"] == "true")
        #expect(fields["paused"] == nil)
    }

    @Test func neverShowsAnUnfinishedTorrentAsComplete() {
        #expect(Formatters.percent(0.99999) != "100%")
        #expect(Formatters.percent(1) == "100%")
    }

    @Test func rotatesAndBoundsTheLog() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let writer = LogFileWriter(directory: folder, fileName: "t.log", maxBytes: 400)
        for index in 0..<100 { writer.append(level: "info", category: "test", message: "line \(index)") }
        let files = writer.existingFileURLs()
        #expect(files.count == 2)
        let sizes = files.compactMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }
        #expect(sizes.allSatisfy { $0 < 500 })
    }
}

struct ServerFinderTests {
    @Test func tellsQBittorrentFromOtherWebServers() {
        #expect(ServerFinder.needsPassword(status: 200, body: "v5.3.1") == false)
        #expect(ServerFinder.needsPassword(status: 403, body: "Forbidden") == true)
        #expect(ServerFinder.needsPassword(status: 200, body: "<!DOCTYPE html>") == nil)
        #expect(ServerFinder.needsPassword(status: 403, body: "<html>403</html>") == nil)
        #expect(ServerFinder.needsPassword(status: 404, body: "Not Found") == nil)
    }

    @Test func asksTheRememberedServerFirstAndOnce() throws {
        let remembered = try #require(URL(string: "http://arch:8090"))
        let candidates = ServerFinder.candidates(remembered: remembered)
        #expect(candidates.first == remembered)
        #expect(candidates.filter { $0 == remembered }.count == 1)
    }

    @Test(arguments: [
        (UInt32(0x6440_0001), true), (0x647F_FFFE, true), (0x6480_0001, false), (0xC0A8_0101, false),
    ])
    func knowsATailscaleAddress(address: UInt32, expected: Bool) {
        #expect(ServerFinder.isTailscaleAddress(address) == expected)
    }
}
