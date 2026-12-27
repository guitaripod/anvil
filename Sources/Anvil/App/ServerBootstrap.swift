import Foundation

struct ServerSession: Sendable, Equatable {
    let baseURL: URL
    let username: String
    let password: String
}

enum ServerBootstrap {
    private static let baseURLKey = "anvil_base_url"
    private static let usernameKey = "anvil_username"
    private static let passwordKey = "anvil_password"
    private static let lastURLKey = "anvil_last_base_url"

    static let defaultPort = 8080

    static func session() -> ServerSession? {
        if let simulated = simulatorSession() { return simulated }
        guard let urlString = UserDefaults.standard.string(forKey: baseURLKey),
              let url = URL(string: urlString)
        else { return nil }
        return ServerSession(
            baseURL: url,
            username: UserDefaults.standard.string(forKey: usernameKey) ?? "",
            password: KeychainHelper.load(key: passwordKey) ?? ""
        )
    }

    static func save(_ session: ServerSession) {
        UserDefaults.standard.set(session.baseURL.absoluteString, forKey: baseURLKey)
        UserDefaults.standard.set(session.baseURL.absoluteString, forKey: lastURLKey)
        UserDefaults.standard.set(session.username, forKey: usernameKey)
        KeychainHelper.save(key: passwordKey, value: session.password)
    }

    static func lastBaseURL() -> URL? {
        UserDefaults.standard.string(forKey: lastURLKey).flatMap(URL.init(string:))
    }

    static func lastUsername() -> String? {
        UserDefaults.standard.string(forKey: usernameKey)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: baseURLKey)
        KeychainHelper.delete(key: passwordKey)
    }

    /// Turns what a person typed into a server address, assuming `http` when no scheme is given.
    static func address(from input: String) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "http://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host(), !host.isEmpty
        else { return nil }
        return url
    }

    /// Signs a simulator run straight into a test server, for screenshots. Never compiled into a device build.
    private static func simulatorSession() -> ServerSession? {
        #if targetEnvironment(simulator)
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["ANVIL_SERVER"].flatMap(URL.init(string:)) else { return nil }
        return ServerSession(baseURL: url, username: environment["ANVIL_USER"] ?? "", password: environment["ANVIL_PASSWORD"] ?? "")
        #else
        return nil
        #endif
    }
}
