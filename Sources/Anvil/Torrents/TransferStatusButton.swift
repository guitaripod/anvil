import UIKit

/// The live speeds in the toolbar. Tapping it offers the alternative speed limits.
final class TransferStatusButton: UIButton {
    private struct Reading: Equatable {
        var down: Int64 = 0
        var up: Int64 = 0
        var limited = false
        var offline = false
    }

    private var reading: Reading?
    private var toggleLimits: (() -> Void)?

    convenience init(toggleLimits: @escaping () -> Void) {
        self.init(configuration: .plain())
        self.toggleLimits = toggleLimits
        showsMenuAsPrimaryAction = true
        menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] completion in
            guard let self else { return completion([]) }
            completion([limitsAction()])
        }])
    }

    func update(server: ServerState, offline: Bool) {
        let next = Reading(
            down: server.downloadSpeed,
            up: server.uploadSpeed,
            limited: server.usesAlternativeSpeedLimits,
            offline: offline
        )
        guard next != reading else { return }
        reading = next

        var configuration = UIButton.Configuration.plain()
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
        configuration.imagePadding = 6
        let text = offline ? "Offline, retrying" : "↓ \(Formatters.speed(next.down))   ↑ \(Formatters.speed(next.up))"
        var title = AttributedString(text)
        title.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        configuration.attributedTitle = title
        configuration.baseForegroundColor = offline ? .systemOrange : .label
        if offline {
            configuration.image = UIImage(systemName: "wifi.exclamationmark")
        } else if next.limited {
            configuration.image = UIImage(systemName: "tortoise.fill")
        }
        self.configuration = configuration
        accessibilityLabel = offline ? text : "Download \(Formatters.speed(next.down)), upload \(Formatters.speed(next.up))"
        sizeToFit()
    }

    private func limitsAction() -> UIAction {
        UIAction(
            title: "Alternative speed limits",
            image: UIImage(systemName: "tortoise"),
            state: reading?.limited == true ? .on : .off
        ) { [weak self] _ in self?.toggleLimits?() }
    }
}
