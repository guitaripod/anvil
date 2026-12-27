import UIKit

struct TorrentRowConfiguration: UIContentConfiguration, Hashable {
    let torrent: Torrent

    func makeContentView() -> UIView & UIContentView {
        TorrentRowContentView(configuration: self)
    }

    func updated(for state: UIConfigurationState) -> TorrentRowConfiguration { self }
}

final class TorrentRowContentView: UIView, UIContentView {
    var configuration: UIContentConfiguration {
        didSet { apply() }
    }

    private let nameLabel = UILabel()
    private let progressBar = ProgressBar()
    private let detailLabel = UILabel()

    init(configuration: TorrentRowConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)

        nameLabel.font = Theme.font(.subheadline, weight: .semibold)
        nameLabel.numberOfLines = 2
        nameLabel.lineBreakMode = .byTruncatingMiddle
        detailLabel.numberOfLines = 2
        for label in [nameLabel, detailLabel] {
            label.adjustsFontForContentSizeCategory = true
        }

        let stack = UIStackView(arrangedSubviews: [nameLabel, progressBar, detailLabel])
        stack.axis = .vertical
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let bottom = stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -11)
        bottom.priority = .init(999)
        NSLayoutConstraint.activate([
            progressBar.heightAnchor.constraint(equalToConstant: 4),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 11),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            bottom,
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        apply()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func apply() {
        guard let torrent = (configuration as? TorrentRowConfiguration)?.torrent else { return }
        nameLabel.text = torrent.name
        progressBar.isHidden = torrent.isComplete
        progressBar.fillColor = torrent.state.color
        progressBar.progress = torrent.progress
        detailLabel.attributedText = Self.statusLine(for: torrent)
        accessibilityLabel = "\(torrent.name), \(torrent.state.label), \(Self.detail(for: torrent))"
    }

    private static func statusLine(for torrent: Torrent) -> NSAttributedString {
        let stateFont = Theme.font(.caption1, weight: .semibold)
        let symbol = NSTextAttachment()
        symbol.image = UIImage(systemName: torrent.state.symbol, withConfiguration: UIImage.SymbolConfiguration(font: stateFont))?
            .withTintColor(torrent.state.color, renderingMode: .alwaysOriginal)
        let line = NSMutableAttributedString(attachment: symbol)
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
