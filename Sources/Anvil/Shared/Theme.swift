import UIKit

enum Theme {
    static let accent = UIColor.systemTeal
    static let downloadColor = UIColor.systemBlue
    static let uploadColor = UIColor.systemGreen
    static let errorColor = UIColor.systemRed
    static let stoppedColor = UIColor.systemGray
    static let checkingColor = UIColor.systemOrange
    static let queuedColor = UIColor.systemPurple

    private struct FontKey: Hashable {
        let style: UIFont.TextStyle
        let weight: CGFloat
        let monospacedDigits: Bool
        let category: UIContentSizeCategory
    }

    @MainActor private static var fonts: [FontKey: UIFont] = [:]

    /// A text style at a chosen weight that still follows Dynamic Type, built once per text size.
    @MainActor
    static func font(_ style: UIFont.TextStyle, weight: UIFont.Weight, monospacedDigits: Bool = false) -> UIFont {
        let key = FontKey(style: style, weight: weight.rawValue, monospacedDigits: monospacedDigits, category: UIApplication.shared.preferredContentSizeCategory)
        if let font = fonts[key] { return font }
        let font = makeFont(style, weight: weight, monospacedDigits: monospacedDigits)
        fonts[key] = font
        return font
    }

    private static func makeFont(_ style: UIFont.TextStyle, weight: UIFont.Weight, monospacedDigits: Bool) -> UIFont {
        let size = UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
        let base = monospacedDigits
            ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : UIFont.systemFont(ofSize: size, weight: weight)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
}

extension TorrentState {
    var color: UIColor {
        switch self {
        case .error, .missingFiles: return Theme.errorColor
        case .pausedDL, .pausedUP, .stoppedDL, .stoppedUP, .unknown: return Theme.stoppedColor
        case .checkingDL, .checkingUP, .checkingResumeData, .moving, .allocating: return Theme.checkingColor
        case .queuedDL, .queuedUP: return Theme.queuedColor
        case .uploading, .stalledUP, .forcedUP: return Theme.uploadColor
        case .downloading, .metaDL, .forcedMetaDL, .stalledDL, .forcedDL: return Theme.downloadColor
        }
    }

    var label: String {
        switch self {
        case .error: return "Error"
        case .missingFiles: return "Files missing"
        case .uploading: return "Seeding"
        case .stalledUP: return "Seeding"
        case .queuedUP, .queuedDL: return "Queued"
        case .checkingUP, .checkingDL, .checkingResumeData: return "Checking"
        case .forcedUP: return "Forced seeding"
        case .pausedUP, .stoppedUP: return "Completed"
        case .downloading: return "Downloading"
        case .metaDL, .forcedMetaDL: return "Fetching metadata"
        case .stalledDL: return "Stalled"
        case .forcedDL: return "Forced download"
        case .pausedDL, .stoppedDL: return "Stopped"
        case .allocating: return "Allocating"
        case .moving: return "Moving"
        case .unknown: return "Unknown"
        }
    }

    var symbol: String {
        switch self {
        case .error, .missingFiles: return "exclamationmark.triangle.fill"
        case .pausedUP, .stoppedUP: return "checkmark.circle.fill"
        case .pausedDL, .stoppedDL: return "pause.circle.fill"
        case .checkingDL, .checkingUP, .checkingResumeData: return "magnifyingglass.circle.fill"
        case .moving: return "folder.circle.fill"
        case .allocating: return "square.dashed"
        case .queuedDL, .queuedUP: return "clock.fill"
        case .uploading, .stalledUP, .forcedUP: return "arrow.up.circle.fill"
        case .downloading, .metaDL, .forcedMetaDL, .stalledDL, .forcedDL: return "arrow.down.circle.fill"
        case .unknown: return "questionmark.circle.fill"
        }
    }
}
