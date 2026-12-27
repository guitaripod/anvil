import Foundation

/// One call to the qBittorrent Web API v2.
struct QBitRequest: Sendable {
    var path: String
    var query: [URLQueryItem] = []
    var body: Data?
    var contentType: String?

    var isPost: Bool { body != nil }

    func urlRequest(baseURL: URL) throws -> URLRequest {
        let root = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard var components = URLComponents(string: root + "/api/v2/" + path) else {
            throw APIError.invalidURL
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw APIError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = isPost ? "POST" : "GET"
        request.httpBody = body
        request.setValue(root, forHTTPHeaderField: "Referer")
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        return request
    }

    private static func get(_ path: String, _ query: [URLQueryItem] = []) -> QBitRequest {
        QBitRequest(path: path, query: query)
    }

    private static func post(_ path: String, _ fields: [(String, String)] = []) -> QBitRequest {
        QBitRequest(
            path: path,
            body: Data(FormEncoding.urlEncoded(fields).utf8),
            contentType: "application/x-www-form-urlencoded"
        )
    }

    private static func post(_ path: String, hashes: [String], _ fields: [(String, String)] = []) -> QBitRequest {
        post(path, [("hashes", hashes.joined(separator: "|"))] + fields)
    }

    static let version = get("app/version")
    static let apiVersion = get("app/webapiVersion")
    static let preferences = get("app/preferences")

    static func login(username: String, password: String) -> QBitRequest {
        post("auth/login", [("username", username), ("password", password)])
    }

    static func maindata(rid: Int) -> QBitRequest {
        get("sync/maindata", [URLQueryItem(name: "rid", value: "\(rid)")])
    }

    static func files(hash: String) -> QBitRequest {
        get("torrents/files", [URLQueryItem(name: "hash", value: hash)])
    }

    static func trackers(hash: String) -> QBitRequest {
        get("torrents/trackers", [URLQueryItem(name: "hash", value: hash)])
    }

    static func start(_ hashes: [String]) -> QBitRequest { post("torrents/start", hashes: hashes) }
    static func stop(_ hashes: [String]) -> QBitRequest { post("torrents/stop", hashes: hashes) }
    static func recheck(_ hashes: [String]) -> QBitRequest { post("torrents/recheck", hashes: hashes) }
    static func reannounce(_ hashes: [String]) -> QBitRequest { post("torrents/reannounce", hashes: hashes) }

    static func forceStart(_ hashes: [String], _ value: Bool) -> QBitRequest {
        post("torrents/setForceStart", hashes: hashes, [("value", "\(value)")])
    }

    static func delete(_ hashes: [String], deleteFiles: Bool) -> QBitRequest {
        post("torrents/delete", hashes: hashes, [("deleteFiles", "\(deleteFiles)")])
    }

    static func setLocation(_ hashes: [String], _ location: String) -> QBitRequest {
        post("torrents/setLocation", hashes: hashes, [("location", location)])
    }

    static func setCategory(_ hashes: [String], _ category: String) -> QBitRequest {
        post("torrents/setCategory", hashes: hashes, [("category", category)])
    }

    static func rename(hash: String, name: String) -> QBitRequest {
        post("torrents/rename", [("hash", hash), ("name", name)])
    }

    static func filePriority(hash: String, index: Int, priority: Int) -> QBitRequest {
        post("torrents/filePrio", [("hash", hash), ("id", "\(index)"), ("priority", "\(priority)")])
    }

    static let toggleAlternativeSpeedLimits = post("transfer/toggleSpeedLimitsMode")

    static func add(_ submission: AddSubmission) -> QBitRequest {
        let boundary = "anvil-\(UUID().uuidString)"
        return QBitRequest(
            path: "torrents/add",
            body: FormEncoding.multipart(fields: submission.fields, files: submission.attachments, boundary: boundary),
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
    }
}

/// Everything the add call takes: magnet or HTTP links, .torrent files and options.
struct AddSubmission: Sendable {
    var links: [String] = []
    var attachments: [TorrentAttachment] = []
    var savePath = ""
    var category = ""
    var startStopped = false
    var skipHashCheck = false
    var sequential = false

    var fields: [(String, String)] {
        var fields: [(String, String)] = []
        if !links.isEmpty { fields.append(("urls", links.joined(separator: "\n"))) }
        if !savePath.isEmpty { fields.append(("savepath", savePath)) }
        if !category.isEmpty { fields.append(("category", category)) }
        fields.append(("stopped", "\(startStopped)"))
        fields.append(("skip_checking", "\(skipHashCheck)"))
        fields.append(("sequentialDownload", "\(sequential)"))
        return fields
    }
}

struct TorrentAttachment: Sendable, Hashable {
    let filename: String
    let data: Data
}
