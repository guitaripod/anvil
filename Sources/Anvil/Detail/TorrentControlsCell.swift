import UIKit

/// The two buttons that start, stop and force a torrent.
struct TorrentControlsConfiguration: UIContentConfiguration {
    let isStopped: Bool
    let isForced: Bool
    let toggle: @MainActor () -> Void
    let force: @MainActor () -> Void

    func makeContentView() -> UIView & UIContentView {
        TorrentControlsContentView(configuration: self)
    }

    func updated(for state: UIConfigurationState) -> TorrentControlsConfiguration { self }
}

final class TorrentControlsContentView: UIView, UIContentView {
    var configuration: UIContentConfiguration {
        didSet { apply() }
    }

    private let toggleButton = UIButton()
    private let forceButton = UIButton()

    private var current: TorrentControlsConfiguration? { configuration as? TorrentControlsConfiguration }

    init(configuration: TorrentControlsConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)
        toggleButton.addAction(UIAction { [weak self] _ in self?.current?.toggle() }, for: .touchUpInside)
        forceButton.addAction(UIAction { [weak self] _ in self?.current?.force() }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [toggleButton, forceButton])
        stack.spacing = 12
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let bottom = stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        bottom.priority = .init(999)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.heightAnchor.constraint(greaterThanOrEqualToConstant: 50),
            bottom,
        ])
        apply()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func apply() {
        guard let current else { return }
        var toggle = UIButton.Configuration.filled()
        toggle.title = current.isStopped ? "Start" : "Stop"
        toggle.image = UIImage(systemName: current.isStopped ? "play.fill" : "pause.fill")
        toggle.baseBackgroundColor = current.isStopped ? Theme.uploadColor : Theme.checkingColor
        toggle.baseForegroundColor = .white

        var force = UIButton.Configuration.gray()
        force.title = current.isForced ? "Unforce" : "Force Start"
        force.image = UIImage(systemName: current.isForced ? "bolt.slash.fill" : "bolt.fill")
        force.baseBackgroundColor = .secondarySystemGroupedBackground

        toggleButton.configuration = Self.shaped(toggle)
        forceButton.configuration = Self.shaped(force)
    }

    private static func shaped(_ base: UIButton.Configuration) -> UIButton.Configuration {
        var configuration = base
        configuration.imagePadding = 8
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .large
        return configuration
    }
}
