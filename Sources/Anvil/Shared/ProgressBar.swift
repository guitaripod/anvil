import UIKit

final class ProgressBar: UIView {
    var progress: Double = 0 {
        didSet { setNeedsLayout() }
    }

    var fillColor: UIColor = Theme.accent {
        didSet { fill.backgroundColor = fillColor }
    }

    private let fill = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .tertiarySystemFill
        fill.backgroundColor = fillColor
        clipsToBounds = true
        addSubview(fill)
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: 4)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        fill.layer.cornerRadius = bounds.height / 2
        let width = bounds.width * max(0, min(1, progress))
        let x = effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.width - width : 0
        fill.frame = CGRect(x: x, y: 0, width: width, height: bounds.height)
    }
}
