import Foundation

enum Formatters {
    static func speed(_ bytesPerSecond: Int64) -> String {
        "\(byteCount(max(0, bytesPerSecond)))/s"
    }

    static func byteCount(_ bytes: Int64) -> String {
        let units: [(String, Double)] = [
            ("TB", 1_099_511_627_776),
            ("GB", 1_073_741_824),
            ("MB", 1_048_576),
            ("KB", 1024),
        ]
        let magnitude = Double(max(0, bytes))
        for (unit, divisor) in units where magnitude >= divisor {
            let value = magnitude / divisor
            let digits = value >= 100 ? 0 : value >= 10 ? 1 : 2
            return "\(value.formatted(.number.precision(.fractionLength(digits)).grouping(.never))) \(unit)"
        }
        return "\(Int64(magnitude)) B"
    }

    /// Rounds down, so a torrent never reads as complete before it is.
    static func percent(_ progress: Double) -> String {
        let tenths = (max(0, min(1, progress)) * 1000).rounded(.down) / 10
        return "\(tenths.formatted(.number.precision(.fractionLength(tenths == 100 ? 0 : 1))))%"
    }

    static func ratio(_ value: Double) -> String {
        guard value.isFinite, value >= 0 else { return "∞" }
        return value.formatted(.number.precision(.fractionLength(2)).grouping(.never))
    }

    /// Nil when the server reports no estimate.
    static func eta(_ seconds: Int64) -> String? {
        guard seconds > 0, seconds < 8_640_000 else { return nil }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3600
        let minutes = (seconds % 3600) / 60
        if days >= 1 { return "\(days)d \(hours)h" }
        if hours >= 1 { return "\(hours)h \(minutes)m" }
        if minutes >= 1 { return "\(minutes)m" }
        return "\(seconds)s"
    }

    static func duration(_ seconds: Int64) -> String {
        guard seconds > 0 else { return "—" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3600
        let minutes = (seconds % 3600) / 60
        if days >= 1 { return "\(days)d \(hours)h" }
        if hours >= 1 { return "\(hours)h \(minutes)m" }
        return minutes >= 1 ? "\(minutes)m" : "< 1m"
    }

    static func relativeDate(_ timestamp: Int64) -> String {
        guard timestamp > 0 else { return "—" }
        return Date(timeIntervalSince1970: TimeInterval(timestamp)).formatted(.relative(presentation: .named))
    }

    static func absoluteDate(_ timestamp: Int64) -> String {
        guard timestamp > 0 else { return "—" }
        return Date(timeIntervalSince1970: TimeInterval(timestamp)).formatted(date: .abbreviated, time: .shortened)
    }
}
