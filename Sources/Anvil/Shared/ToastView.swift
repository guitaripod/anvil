import UIKit

final class ToastView: UIView {
    private let label = UILabel()

    private init(text: String, symbol: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = UIColor.label.withAlphaComponent(0.92)
        layer.cornerRadius = 20
        layer.cornerCurve = .continuous

        label.text = text
        label.font = Theme.font(.subheadline, weight: .semibold)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .systemBackground
        label.numberOfLines = 2

        let icon = UIImageView(image: UIImage(systemName: symbol))
        icon.tintColor = .systemBackground
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Shows a short confirmation above the bottom edge of `parent` with a success haptic.
    static func show(_ text: String, symbol: String = "checkmark.circle.fill", in parent: UIView) {
        let toast = ToastView(text: text, symbol: symbol)
        parent.addSubview(toast)
        NSLayoutConstraint.activate([
            toast.centerXAnchor.constraint(equalTo: parent.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: parent.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            toast.widthAnchor.constraint(lessThanOrEqualTo: parent.widthAnchor, constant: -32),
        ])
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: text)
        toast.alpha = 0
        toast.transform = CGAffineTransform(translationX: 0, y: 12)
        UIView.animate(withDuration: 0.25) {
            toast.alpha = 1
            toast.transform = .identity
        } completion: { _ in
            UIView.animate(withDuration: 0.25, delay: 1.6) {
                toast.alpha = 0
            } completion: { _ in
                toast.removeFromSuperview()
            }
        }
    }
}
