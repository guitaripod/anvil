import Foundation

struct FoundServer: Sendable, Equatable {
    let url: URL
    let needsPassword: Bool
    let torrentCount: Int?

    var name: String {
        "\(url.host() ?? url.absoluteString):\(url.port ?? 80)"
    }
}

/// Finds qBittorrent servers by asking the usual machine names, which Tailscale's MagicDNS resolves on any device signed into the tailnet.
enum ServerFinder {
    static let hosts = ["qbittorrent", "qbit", "seedbox", "nas", "server", "homeserver", "arch"]
    static let ports = [8080, 8090, 8118]

    static func candidates(remembered: URL?) -> [URL] {
        if let simulated = simulatorCandidates() { return simulated }
        let guesses = hosts.flatMap { host in ports.compactMap { URL(string: "http://\(host):\($0)") } }
        guard let remembered else { return guesses }
        return [remembered] + guesses.filter { $0 != remembered }
    }

    /// Every candidate that answers as qBittorrent, those open without a password first.
    static func search(_ candidates: [URL], timeout: TimeInterval = 4) async -> [FoundServer] {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let found = await withTaskGroup(of: (Int, FoundServer?).self) { group in
            for (index, url) in candidates.enumerated() {
                group.addTask { (index, await probe(url, using: session)) }
            }
            var answers: [(Int, FoundServer)] = []
            for await (index, server) in group {
                if let server { answers.append((index, server)) }
            }
            return answers.sorted { $0.0 < $1.0 }.map(\.1)
        }
        return found.filter { !$0.needsPassword } + found.filter(\.needsPassword)
    }

    /// Reads an unauthenticated version request: `nil` when the answer isn't qBittorrent's.
    static func needsPassword(status: Int, body: String) -> Bool? {
        if status == 403, body == "Forbidden" { return true }
        if status == 200, body.hasPrefix("v"), body.count < 32 { return false }
        return nil
    }

    /// Whether a VPN interface holds an address in Tailscale's range.
    static var isOnTailnet: Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return false }
        defer { freeifaddrs(list) }
        return sequence(first: list, next: { $0?.pointee.ifa_next }).contains { entry in
            guard let interface = entry?.pointee,
                  let address = interface.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: interface.ifa_name).hasPrefix("utun")
            else { return false }
            let raw = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            return isTailscaleAddress(UInt32(bigEndian: raw))
        }
    }

    static func isTailscaleAddress(_ address: UInt32) -> Bool {
        address >> 22 == 0x6440_0000 >> 22
    }

    /// Keeps a test run on its throwaway server. Never compiled into a device build.
    private static func simulatorCandidates() -> [URL]? {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["ANVIL_CANDIDATES"]?.split(separator: ",").compactMap { URL(string: String($0)) }
        #else
        return nil
        #endif
    }

    private static func probe(_ url: URL, using session: URLSession) async -> FoundServer? {
        guard let (status, body) = await get(url, "api/v2/app/version", using: session),
              let locked = needsPassword(status: status, body: body)
        else { return nil }
        var count: Int?
        if !locked, let (status, body) = await get(url, "api/v2/torrents/count", using: session), status == 200 {
            count = Int(body)
        }
        return FoundServer(url: url, needsPassword: locked, torrentCount: count)
    }

    private static func get(_ base: URL, _ path: String, using session: URLSession) async -> (Int, String)? {
        guard let (data, response) = try? await session.data(from: base.appending(path: path)),
              let http = response as? HTTPURLResponse
        else { return nil }
        return (http.statusCode, String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
