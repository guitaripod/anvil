import Foundation

enum APIError: Error, LocalizedError, Equatable, Sendable {
    case invalidURL
    case unreachable(String)
    case badCredentials
    case banned
    case http(status: Int, message: String)
    case unreadableResponse
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "That server address isn't valid."
        case .unreachable(let reason): return reason
        case .badCredentials: return "The server didn't accept that username and password."
        case .banned: return "The server has blocked this device after too many failed sign-ins. Try again later."
        case .http(let status, let message): return message.isEmpty ? "The server answered with HTTP \(status)." : message
        case .unreadableResponse: return "That doesn't look like a qBittorrent Web UI."
        case .rejected(let reason): return reason
        }
    }
}

/// Talks to one qBittorrent server, signing in only when the server asks for it.
actor APIClient {
    nonisolated let session: ServerSession
    private let urlSession: URLSession
    private var signIn: Task<Void, Error>?
    private var credentialsRejected = false

    init(session: ServerSession) {
        self.session = session
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 60
        configuration.waitsForConnectivity = false
        urlSession = URLSession(configuration: configuration)
    }

    @discardableResult
    func send(_ request: QBitRequest) async throws -> Data {
        var (data, status) = try await perform(request)
        if status == 403 {
            try await authenticate()
            (data, status) = try await perform(request)
        }
        guard (200...299).contains(status) else {
            throw APIError.http(status: status, message: Self.text(data))
        }
        return data
    }

    func decode<Value: Decodable & Sendable>(_ type: Value.Type, from request: QBitRequest) async throws -> Value {
        let data = try await send(request)
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            AppLogger.error("Decoding \(type) from \(request.path) failed: \(error)", .network)
            throw APIError.unreadableResponse
        }
    }

    func string(_ request: QBitRequest) async throws -> String {
        Self.text(try await send(request))
    }

    /// Signs in once however many requests are waiting, and never retries rejected credentials, which would get the device banned.
    private func authenticate() async throws {
        if credentialsRejected { throw APIError.badCredentials }
        if let signIn { return try await signIn.value }
        let task = Task { try await performSignIn() }
        signIn = task
        defer { signIn = nil }
        do {
            try await task.value
        } catch APIError.badCredentials {
            credentialsRejected = true
            throw APIError.badCredentials
        }
    }

    private func performSignIn() async throws {
        guard !session.password.isEmpty else { throw APIError.badCredentials }
        let (data, status) = try await perform(.login(username: session.username, password: session.password))
        if status == 401 { throw APIError.badCredentials }
        if status == 403 { throw APIError.banned }
        guard (200...299).contains(status) else {
            throw APIError.http(status: status, message: Self.text(data))
        }
        if Self.text(data).hasPrefix("Fails") { throw APIError.badCredentials }
        AppLogger.info("Signed in", .network)
    }

    private func perform(_ request: QBitRequest) async throws -> (Data, Int) {
        let urlRequest = try request.urlRequest(baseURL: session.baseURL)
        do {
            let (data, response) = try await urlSession.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else { throw APIError.unreadableResponse }
            return (data, http.statusCode)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw APIError.unreachable(error.localizedDescription)
        }
    }

    private static func text(_ data: Data) -> String {
        String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension APIClient {
    /// Adds torrents and reports how many the server took.
    func add(_ submission: AddSubmission) async throws -> Int {
        let requested = submission.links.count + submission.attachments.count
        let data: Data
        do {
            data = try await send(.add(submission))
        } catch APIError.http(let status, _) where status == 409 {
            throw APIError.rejected("qBittorrent didn't add it. It may already be in the list.")
        } catch APIError.http(let status, _) where status == 415 {
            throw APIError.rejected("That file isn't a valid torrent.")
        }
        if let summary = try? JSONDecoder().decode(AddSummary.self, from: data) {
            return summary.successCount + summary.pendingCount
        }
        if Self.text(data).hasPrefix("Fails") {
            throw APIError.rejected("qBittorrent didn't add it. It may already be in the list.")
        }
        return requested
    }

    private struct AddSummary: Decodable {
        let successCount: Int
        let pendingCount: Int

        enum CodingKeys: String, CodingKey {
            case successCount = "success_count"
            case pendingCount = "pending_count"
        }
    }
}
