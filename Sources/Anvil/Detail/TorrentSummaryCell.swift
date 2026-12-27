import UIKit

/// The name, state, progress and speeds at the top of a torrent.
struct TorrentSummaryConfiguration: UIContentConfiguration, Hashable {
    let torrent: Torrent

    func makeContentView() -> UIView & UIContentView {
        TorrentSummaryContentView(configuration: self)
    }

    func updated(for state: UIConfigurationState) -> TorrentSummaryConfiguration { self }
}

final class TorrentSummaryContentView: UIView, UIContentView {
    var configuration: UIContentConfiguration {
        didSet { apply() }
    }

    private let nameLabel = UILabel()
    private let stateLabel = UILabel()
    private let percentLabel = UILabel()
    private let progressBar = ProgressBar()
    private let speedLabel = UILabel()

    init(configuration: TorrentSummaryConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)

        nameLabel.font = Theme.font(.headline, weight: .semibold)
        nameLabel.numberOfLines = 0
        stateLabel.font = Theme.font(.subheadline, weight: .semibold)
        percentLabel.font = Theme.font(.title2, weight: .bold, monospacedDigits: true)
        speedLabel.font = Theme.font(.subheadline, weight: .medium, monospacedDigits: true)
        speedLabel.textColor = .secondaryLabel
        speedLabel.numberOfLines = 0
        for label in [nameLabel, stateLabel, percentLabel, speedLabel] {
            label.adjustsFontForContentSizeCategory = true
        }
        percentLabel.setContentHuggingPriority(.required, for: .horizontal)
        percentLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stateRow = UIStackView(arrangedSubviews: [stateLabel, percentLabel])
        stateRow.alignment = .bottom
        stateRow.spacing = 8

        let stack = UIStackView(arrangedSubviews: [nameLabel, stateRow, progressBar, speedLabel])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let bottom = stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        bottom.priority = .init(999)
        NSLayoutConstraint.activate([
            progressBar.heightAnchor.constraint(equalToConstant: 8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            bottom,
        ])
        apply()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func apply() {
        guard let torrent = (configuration as? TorrentSummaryConfiguration)?.torrent else { return }
        nameLabel.text = torrent.name
        stateLabel.text = torrent.state.label
        stateLabel.textColor = torrent.state.color
        percentLabel.text = Formatters.percent(torrent.progress)
        progressBar.fillColor = torrent.state.color
        progressBar.progress = torrent.progress
        var speeds = "↓ \(Formatters.speed(torrent.dlspeed))   ↑ \(Formatters.speed(torrent.upspeed))"
        if torrent.state.isDownloading, let eta = Formatters.eta(torrent.eta) { speeds += "   \(eta) left" }
        speedLabel.text = speeds
    }
}
