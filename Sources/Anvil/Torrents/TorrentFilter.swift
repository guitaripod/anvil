import UIKit

enum TorrentFilter: Int, CaseIterable, Sendable {
    case all, downloading, seeding, active, completed, stopped, errored

    var title: String {
        switch self {
        case .all: return "All"
        case .downloading: return "Downloading"
        case .seeding: return "Seeding"
        case .active: return "Active"
        case .completed: return "Completed"
        case .stopped: return "Stopped"
        case .errored: return "Errored"
        }
    }

    var symbol: String {
        switch self {
        case .all: return "tray.full"
        case .downloading: return "arrow.down"
        case .seeding: return "arrow.up"
        case .active: return "bolt"
        case .completed: return "checkmark"
        case .stopped: return "pause"
        case .errored: return "exclamationmark.triangle"
        }
    }

    var tint: UIColor {
        switch self {
        case .all: return Theme.accent
        case .downloading: return Theme.downloadColor
        case .seeding, .completed: return Theme.uploadColor
        case .active: return Theme.queuedColor
        case .stopped: return Theme.stoppedColor
        case .errored: return Theme.errorColor
        }
    }

    func includes(_ torrent: Torrent) -> Bool {
        switch self {
        case .all: return true
        case .downloading: return torrent.state.isDownloading && !torrent.state.isStopped
        case .seeding: return torrent.state.isSeeding
        case .active: return torrent.isActive
        case .completed: return torrent.isComplete
        case .stopped: return torrent.state.isStopped
        case .errored: return torrent.state.isErrored
        }
    }
}
