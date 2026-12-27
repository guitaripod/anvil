import UIKit

/// The top of the setup screen: what the tailnet search is doing and one button for each server it found.
final class ServerFinderView: UIStackView {
    var onPick: ((FoundServer) -> Void)?
    var onSearchAgain: (() -> Void)?

    private let statusLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)

    override init(frame: CGRect) {
        super.init(frame: frame)
        axis = .vertical
        spacing = 10
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showSearching() {
        reset(status: "Looking for your server on Tailscale…")
        addArrangedSubview(spinner)
        spinner.startAnimating()
    }

    func show(_ servers: [FoundServer], onTailnet: Bool) {
        if servers.isEmpty {
            reset(status: onTailnet
                ? "No server found on your tailnet. Enter its address below."
                : "Turn on Tailscale and come back, or enter your server's address below.")
            addArrangedSubview(makeButton(title: "Search Again", subtitle: nil, prominent: false) { [weak self] in
                self?.onSearchAgain?()
            })
            return
        }
        reset(status: nil)
        for (index, server) in servers.enumerated() {
            let detail = server.needsPassword
                ? "Needs a password"
                : server.torrentCount.map { "\($0) torrents" }
            addArrangedSubview(makeButton(title: "Connect to \(server.name)", subtitle: detail, prominent: index == 0) { [weak self] in
                self?.onPick?(server)
            })
        }
    }

    private func reset(status: String?) {
        spinner.stopAnimating()
        arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let status else { return }
        statusLabel.text = status
        addArrangedSubview(statusLabel)
        UIAccessibility.post(notification: .announcement, argument: status)
    }

    private func makeButton(title: String, subtitle: String?, prominent: Bool, action: @escaping () -> Void) -> UIButton {
        var configuration = prominent ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        configuration.title = title
        configuration.subtitle = subtitle
        configuration.titleAlignment = .center
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .large
        if prominent { configuration.baseForegroundColor = .white }
        return UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
    }
}
