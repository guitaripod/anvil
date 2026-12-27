import UIKit

/// The row of state filters floating over the list, each with its count.
final class FilterChipsView: UIView {
    var onSelect: ((TorrentFilter) -> Void)?
    private(set) var selected = TorrentFilter.all
    private var counts: [TorrentFilter: Int] = [:]
    private var buttons: [TorrentFilter: UIButton] = [:]
    private var drawn: [TorrentFilter: String] = [:]
    private let scrollView = UIScrollView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.scrollsToTop = false
        scrollView.clipsToBounds = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        let stack = UIStackView()
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        for filter in TorrentFilter.allCases {
            let button = UIButton(primaryAction: UIAction { [weak self] _ in self?.select(filter) })
            buttons[filter] = button
            stack.addArrangedSubview(button)
        }

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
        ])
        render()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: FilterChipsView, _: UITraitCollection) in
            view.drawn = [:]
            view.render()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setCounts(_ counts: [TorrentFilter: Int]) {
        guard counts != self.counts else { return }
        self.counts = counts
        render()
    }

    private func select(_ filter: TorrentFilter) {
        guard filter != selected else { return }
        selected = filter
        UISelectionFeedbackGenerator().selectionChanged()
        render()
        onSelect?(filter)
    }

    private func render() {
        for (filter, button) in buttons {
            let count = counts[filter] ?? 0
            let isSelected = filter == selected
            let appearance = "\(counts.isEmpty) \(count) \(isSelected)"
            guard drawn[filter] != appearance else { continue }
            drawn[filter] = appearance
            button.isHidden = !isSelected && count == 0 && (filter == .errored || filter == .active || filter == .stopped)
            button.configuration = configuration(for: filter, count: count, isSelected: isSelected)
            button.accessibilityTraits = isSelected ? [.button, .selected] : .button
        }
    }

    private func configuration(for filter: TorrentFilter, count: Int, isSelected: Bool) -> UIButton.Configuration {
        var configuration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            configuration = isSelected ? .prominentGlass() : .glass()
        } else {
            configuration = isSelected ? .filled() : .gray()
        }
        configuration.image = UIImage(systemName: filter.symbol)
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .footnote, scale: .medium)
        configuration.imagePadding = 5
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 13, bottom: 8, trailing: 13)
        var title = AttributedString(counts.isEmpty ? filter.title : "\(filter.title) \(count)")
        title.font = Theme.font(.footnote, weight: .semibold, monospacedDigits: true)
        configuration.attributedTitle = title
        if isSelected {
            configuration.baseBackgroundColor = filter.tint
            configuration.baseForegroundColor = .white
        } else {
            configuration.baseForegroundColor = .label
        }
        return configuration
    }
}
