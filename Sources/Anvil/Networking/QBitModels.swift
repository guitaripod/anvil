import Foundation

struct Torrent: Sendable, Hashable, Identifiable {
    let hash: String
    let name: String
    let size: Int64
    let progress: Double
    let dlspeed: Int64
    let upspeed: Int64
    let numSeeds: Int
    let numComplete: Int
    let numLeechs: Int
    let numIncomplete: Int
    let ratio: Double
    let eta: Int64
    let state: TorrentState
    let category: String
    let addedOn: Int64
    let completionOn: Int64
    let downloaded: Int64
    let uploaded: Int64
    let savePath: String
    let magnetUri: String
    let timeActive: Int64
    let lastActivity: Int64
    let forceStart: Bool
    let isPrivate: Bool
    let piecesHave: Int?
    let piecesNum: Int?
    let pieceSize: Int64?
    let comment: String
    let trackersCount: Int?

    var id: String { hash }
    var isComplete: Bool { progress >= 1 }
    var isActive: Bool { dlspeed > 0 || upspeed > 0 }
}

extension Torrent: Decodable {
    private enum CodingKeys: String, CodingKey {
        case hash, name, size, progress, dlspeed, upspeed, ratio, eta, state, category, downloaded, uploaded, comment
        case numSeeds = "num_seeds"
        case numComplete = "num_complete"
        case numLeechs = "num_leechs"
        case numIncomplete = "num_incomplete"
        case addedOn = "added_on"
        case completionOn = "completion_on"
        case savePath = "save_path"
        case magnetUri = "magnet_uri"
        case timeActive = "time_active"
        case lastActivity = "last_activity"
        case forceStart = "force_start"
        case isPrivate = "private"
        case piecesHave = "pieces_have"
        case piecesNum = "pieces_num"
        case pieceSize = "piece_size"
        case trackersCount = "trackers_count"
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys, or fallback: Value) -> Value {
            (try? values.decodeIfPresent(Value.self, forKey: key)) ?? fallback
        }
        hash = try values.decode(String.self, forKey: .hash)
        name = read(.name, or: "")
        size = read(.size, or: 0)
        progress = read(.progress, or: 0)
        dlspeed = read(.dlspeed, or: 0)
        upspeed = read(.upspeed, or: 0)
        numSeeds = read(.numSeeds, or: 0)
        numComplete = read(.numComplete, or: 0)
        numLeechs = read(.numLeechs, or: 0)
        numIncomplete = read(.numIncomplete, or: 0)
        ratio = read(.ratio, or: 0)
        eta = read(.eta, or: 8_640_000)
        state = TorrentState(rawValue: read(.state, or: "")) ?? .unknown
        category = read(.category, or: "")
        addedOn = read(.addedOn, or: 0)
        completionOn = read(.completionOn, or: 0)
        downloaded = read(.downloaded, or: 0)
        uploaded = read(.uploaded, or: 0)
        savePath = read(.savePath, or: "")
        magnetUri = read(.magnetUri, or: "")
        timeActive = read(.timeActive, or: 0)
        lastActivity = read(.lastActivity, or: 0)
        forceStart = read(.forceStart, or: false)
        isPrivate = read(.isPrivate, or: false)
        piecesHave = read(.piecesHave, or: nil)
        piecesNum = read(.piecesNum, or: nil)
        pieceSize = read(.pieceSize, or: nil)
        comment = read(.comment, or: "")
        trackersCount = read(.trackersCount, or: nil)
    }
}

struct ServerState: Sendable, Equatable {
    var downloadSpeed: Int64 = 0
    var uploadSpeed: Int64 = 0
    var sessionDownloaded: Int64 = 0
    var sessionUploaded: Int64 = 0
    var allTimeDownloaded: Int64?
    var allTimeUploaded: Int64?
    var freeSpace: Int64?
    var globalRatio: String?
    var dhtNodes = 0
    var peerConnections: Int?
    var connectionStatus = ""
    var usesAlternativeSpeedLimits = false

    init() {}

    init(raw: [String: Any]) {
        func number(_ key: String) -> Int64? { (raw[key] as? NSNumber)?.int64Value }
        downloadSpeed = number("dl_info_speed") ?? 0
        uploadSpeed = number("up_info_speed") ?? 0
        sessionDownloaded = number("dl_info_data") ?? 0
        sessionUploaded = number("up_info_data") ?? 0
        allTimeDownloaded = number("alltime_dl")
        allTimeUploaded = number("alltime_ul")
        freeSpace = number("free_space_on_disk")
        globalRatio = raw["global_ratio"] as? String
        dhtNodes = Int(number("dht_nodes") ?? 0)
        peerConnections = number("total_peer_connections").map(Int.init)
        connectionStatus = raw["connection_status"] as? String ?? ""
        usesAlternativeSpeedLimits = raw["use_alt_speed_limits"] as? Bool ?? false
    }
}

struct TorrentFile: Decodable, Sendable, Hashable {
    let index: Int
    let name: String
    let size: Int64
    let progress: Double
    let priority: Int
}

struct Tracker: Decodable, Sendable, Hashable {
    let url: String
    let status: Int
    let numSeeds: Int
    let numLeeches: Int
    let numDownloaded: Int
    let msg: String

    enum CodingKeys: String, CodingKey {
        case url, status, msg
        case numSeeds = "num_seeds"
        case numLeeches = "num_leeches"
        case numDownloaded = "num_downloaded"
    }

    var isPeerSource: Bool { url.hasPrefix("**") }
}

struct ServerPreferences: Decodable, Sendable {
    let savePath: String

    enum CodingKeys: String, CodingKey {
        case savePath = "save_path"
    }
}

enum TorrentState: String, Sendable {
    case error, missingFiles
    case uploading, stalledUP, queuedUP, checkingUP, forcedUP, pausedUP, stoppedUP
    case downloading, metaDL, forcedMetaDL, stalledDL, queuedDL, checkingDL, forcedDL, pausedDL, stoppedDL, allocating
    case checkingResumeData, moving, unknown

    var isStopped: Bool {
        switch self {
        case .pausedUP, .pausedDL, .stoppedUP, .stoppedDL: return true
        default: return false
        }
    }

    var isDownloading: Bool {
        switch self {
        case .downloading, .metaDL, .forcedMetaDL, .stalledDL, .queuedDL, .forcedDL, .checkingDL, .allocating: return true
        default: return false
        }
    }

    var isSeeding: Bool {
        switch self {
        case .uploading, .stalledUP, .queuedUP, .forcedUP, .checkingUP: return true
        default: return false
        }
    }

    var isErrored: Bool {
        switch self {
        case .error, .missingFiles: return true
        default: return false
        }
    }
}
