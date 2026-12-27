import UIKit

struct TorrentRowConfiguration: UIContentConfiguration, Hashable {
    let torrent: Torrent

    func makeContentView() -> UIView & UIContentView {
        TorrentRowContentView(configuration: self)
    }

    func updated(for state: UIConfigurationState) -> TorrentRowConfiguration { self }
}

/// Lays itself out by frame: a list this long pays for Auto Layout in every row it scrolls past.
final class TorrentRowContentView: UIView, UIContentView {
    var configuration: UIContentConfiguration {
        didSet { apply() }
    }

    private static let inset = CGSize(width: 16, height: 11)
    private static let spacing: CGFloat = 7
    private static let barHeight: CGFloat = 4
    private static var symbols: [String: UIImage] = [:]

    private let nameLabel = UILabel()
    private let progressBar = ProgressBar()
    private let detailLabel = UILabel()
    private var shown: Torrent?
    private var measured: (width: CGFloat, name: CGFloat, detail: CGFloat)?

    init(configuration: TorrentRowConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)
        nameLabel.numberOfLines = 2
        nameLabel.lineBreakMode = .byTruncatingMiddle
        detailLabel.numberOfLines = 2
        for label in [nameLabel, detailLabel] {
            label.adjustsFontForContentSizeCategory = true
        }
        [nameLabel, progressBar, detailLabel].forEach(addSubview)
        isAccessibilityElement = true
        accessibilityTraits = .button
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: TorrentRowContentView, _: UITraitCollection) in
            view.shown = nil
            view.apply()
        }
        apply()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var accessibilityLabel: String? {
        get { shown.map { "\($0.name), \($0.state.label), \(Self.detail(for: $0))" } }
        set {}
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = max(0, bounds.width - Self.inset.width * 2)
        let heights = heights(for: width)
        var y = Self.inset.height
        nameLabel.frame = CGRect(x: Self.inset.width, y: y, width: width, height: heights.name)
        y += heights.name + Self.spacing
        if !progressBar.isHidden {
            progressBar.frame = CGRect(x: Self.inset.width, y: y, width: width, height: Self.barHeight)
            y += Self.barHeight + Self.spacing
        }
        detailLabel.frame = CGRect(x: Self.inset.width, y: y, width: width, height: heights.detail)
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let heights = heights(for: max(0, size.width - Self.inset.width * 2))
        let bar = progressBar.isHidden ? 0 : Self.barHeight + Self.spacing
        return CGSize(width: size.width, height: Self.inset.height * 2 + heights.name + Self.spacing + bar + heights.detail)
    }

    override func systemLayoutSizeFitting(
        _ targetSize: CGSize, withHorizontalFittingPriority horizontal: UILayoutPriority, verticalFittingPriority vertical: UILayoutPriority
    ) -> CGSize {
        sizeThatFits(targetSize)
    }

    /// Text is measured once per torrent and width, then reused between sizing and layout.
    private func heights(for width: CGFloat) -> (width: CGFloat, name: CGFloat, detail: CGFloat) {
        if let measured, measured.width == width { return measured }
        let limit = CGSize(width: width, height: .greatestFiniteMagnitude)
        let heights = (width, ceil(nameLabel.sizeThatFits(limit).height), ceil(detailLabel.sizeThatFits(limit).height))
        measured = heights
        return heights
    }

    private func apply() {
        guard let torrent = (configuration as? TorrentRowConfiguration)?.torrent, torrent != shown else { return }
        shown = torrent
        measured = nil
        nameLabel.font = Theme.font(.subheadline, weight: .semibold)
        nameLabel.text = torrent.name
        progressBar.isHidden = torrent.isComplete
        progressBar.fillColor = torrent.state.color
        progressBar.progress = torrent.progress
        detailLabel.attributedText = Self.statusLine(for: torrent)
        setNeedsLayout()
        invalidateIntrinsicContentSize()
    }

    private static func symbol(for state: TorrentState, font: UIFont) -> UIImage? {
        let key = "\(state.rawValue) \(font.pointSize)"
        if let image = symbols[key] { return image }
        let image = UIImage(systemName: state.symbol, withConfiguration: UIImage.SymbolConfiguration(font: font))?
            .withTintColor(state.color, renderingMode: .alwaysOriginal)
        symbols[key] = image
        return image
    }

    private static func statusLine(for torrent: Torrent) -> NSAttributedString {
        let stateFont = Theme.font(.caption1, weight: .semibold)
        let attachment = NSTextAttachment()
        attachment.image = symbol(for: torrent.state, font: stateFont)
        let line = NSMutableAttributedString(attachment: attachment)
        line.append(NSAttributedString(
            string: " \(torrent.state.label)",
            attributes: [.font: stateFont, .foregroundColor: torrent.state.color]
        ))
        line.append(NSAttributedString(
            string: "  \(detail(for: torrent))",
            attributes: [
                .font: Theme.font(.caption1, weight: .regular, monospacedDigits: true),
                .foregroundColor: UIColor.secondaryLabel,
            ]
        ))
        return line
    }

    private static func detail(for torrent: Torrent) -> String {
        var parts: [String] = []
        if torrent.isComplete {
            parts.append(Formatters.byteCount(torrent.size))
        } else if torrent.size > 0 {
            parts.append("\(Formatters.percent(torrent.progress)) of \(Formatters.byteCount(torrent.size))")
        }
        if torrent.dlspeed > 0 { parts.append("↓ \(Formatters.speed(torrent.dlspeed))") }
        if torrent.upspeed > 0 { parts.append("↑ \(Formatters.speed(torrent.upspeed))") }
        if torrent.state.isDownloading, let eta = Formatters.eta(torrent.eta) { parts.append("\(eta) left") }
        if torrent.isComplete { parts.append("ratio \(Formatters.ratio(torrent.ratio))") }
        return parts.joined(separator: " · ")
    }
}
