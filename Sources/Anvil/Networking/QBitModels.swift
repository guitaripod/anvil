import Foundation

/// One immutable reading of a torrent. A change arrives as a new instance, so equality is identity and lists of thousands copy and compare cheaply.
final class Torrent: Sendable, Hashable, Identifiable {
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

    /// Reads the held `sync/maindata` fields directly, so a poll never re-encodes a torrent to decode it. A missing or mistyped field takes its default.
    init(hash: String, raw: [String: Any]) {
        func number(_ key: String) -> NSNumber? { raw[key] as? NSNumber }
        func long(_ key: String) -> Int64 { number(key)?.int64Value ?? 0 }
        func text(_ key: String) -> String { raw[key] as? String ?? "" }
        self.hash = hash
        name = text("name")
        size = long("size")
        progress = number("progress")?.doubleValue ?? 0
        dlspeed = long("dlspeed")
        upspeed = long("upspeed")
        numSeeds = number("num_seeds")?.intValue ?? 0
        numComplete = number("num_complete")?.intValue ?? 0
        numLeechs = number("num_leechs")?.intValue ?? 0
        numIncomplete = number("num_incomplete")?.intValue ?? 0
        ratio = number("ratio")?.doubleValue ?? 0
        eta = number("eta")?.int64Value ?? 8_640_000
        state = TorrentState(rawValue: text("state")) ?? .unknown
        category = text("category")
        addedOn = long("added_on")
        completionOn = long("completion_on")
        downloaded = long("downloaded")
        uploaded = long("uploaded")
        savePath = text("save_path")
        magnetUri = text("magnet_uri")
        timeActive = long("time_active")
        lastActivity = long("last_activity")
        forceStart = number("force_start")?.boolValue ?? false
        isPrivate = number("private")?.boolValue ?? false
        piecesHave = number("pieces_have")?.intValue
        piecesNum = number("pieces_num")?.intValue
        pieceSize = number("piece_size")?.int64Value
        comment = text("comment")
        trackersCount = number("trackers_count")?.intValue
    }

    static func == (left: Torrent, right: Torrent) -> Bool { left === right }

    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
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
