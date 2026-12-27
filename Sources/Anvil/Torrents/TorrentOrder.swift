import Foundation

/// How the list is sorted, remembered between launches.
struct TorrentOrder: Equatable {
    enum Key: String, CaseIterable {
        case addedOn = "added_on"
        case name
        case size
        case progress
        case ratio
        case dlspeed
        case upspeed
        case eta
        case state
        case completionOn = "completion_on"

        var title: String {
            switch self {
            case .addedOn: return "Date added"
            case .name: return "Name"
            case .size: return "Size"
            case .progress: return "Progress"
            case .ratio: return "Ratio"
            case .dlspeed: return "Download speed"
            case .upspeed: return "Upload speed"
            case .eta: return "Time left"
            case .state: return "State"
            case .completionOn: return "Date completed"
            }
        }
    }

    var key: Key
    var descending: Bool

    private static let keyDefault = "anvil_sort_key"
    private static let descendingDefault = "anvil_sort_reverse"

    static var remembered: TorrentOrder {
        let defaults = UserDefaults.standard
        return TorrentOrder(
            key: defaults.string(forKey: keyDefault).flatMap(Key.init(rawValue:)) ?? .addedOn,
            descending: defaults.object(forKey: descendingDefault) as? Bool ?? true
        )
    }

    func remember() {
        UserDefaults.standard.set(key.rawValue, forKey: Self.keyDefault)
        UserDefaults.standard.set(descending, forKey: Self.descendingDefault)
    }

    func sorted(_ torrents: [Torrent]) -> [Torrent] {
        torrents.sorted { left, right in
            let result = compare(left, right)
            if result == .orderedSame { return left.hash < right.hash }
            return (result == .orderedAscending) != descending
        }
    }

    private func compare(_ left: Torrent, _ right: Torrent) -> ComparisonResult {
        func order<Value: Comparable>(_ a: Value, _ b: Value) -> ComparisonResult {
            a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
        }
        switch key {
        case .addedOn: return order(left.addedOn, right.addedOn)
        case .name: return left.name.localizedStandardCompare(right.name)
        case .size: return order(left.size, right.size)
        case .progress: return order(left.progress, right.progress)
        case .ratio: return order(left.ratio, right.ratio)
        case .dlspeed: return order(left.dlspeed, right.dlspeed)
        case .upspeed: return order(left.upspeed, right.upspeed)
        case .eta: return order(left.eta, right.eta)
        case .state: return order(left.state.label, right.state.label)
        case .completionOn: return order(left.completionOn, right.completionOn)
        }
    }
}
