import UIKit

final class TorrentTrackersViewController: UIViewController {
    private let store: TorrentStore
    private let torrentHash: String
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>!
    private var trackers: [String: Tracker] = [:]
    private var lastFetched: [Tracker]?
    private let poller = Poller()

    init(store: TorrentStore, hash: String) {
        self.store = store
        torrentHash = hash
        super.init(nibName: nil, bundle: nil)
        title = "Trackers"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never
        contentUnavailableConfiguration = UIContentUnavailableConfiguration.loading()
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Reannounce", primaryAction: UIAction { [weak self] _ in
            self?.reannounce()
        })

        let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .insetGrouped))
        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.allowsSelection = false
        collectionView.delegate = self
        view.addSubview(collectionView)

        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { [weak self] cell, _, url in
            guard let tracker = self?.trackers[url] else { return }
            var content = UIListContentConfiguration.subtitleCell()
            let status = Self.status(of: tracker)
            content.text = tracker.isPeerSource ? tracker.url.trimmingCharacters(in: CharacterSet(charactersIn: "* []")) : tracker.url
            content.textProperties.font = Theme.font(.subheadline, weight: .medium)
            content.textProperties.numberOfLines = 3
            content.secondaryText = Self.detail(of: tracker, status: status.label)
            content.secondaryTextProperties.color = .secondaryLabel
            content.image = UIImage(systemName: "circle.fill")
            content.imageProperties.tintColor = status.color
            content.imageProperties.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 9)
            cell.contentConfiguration = content
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { view, indexPath, url in
            view.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: url)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        poller.start { [weak self] in await self?.refresh() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        poller.stop()
    }

    private func refresh() async {
        do {
            apply(try await store.api.decode([Tracker].self, from: .trackers(hash: torrentHash)))
        } catch is CancellationError {
            return
        } catch {
            AppLogger.error("Trackers refresh failed: \(error.localizedDescription)", .network)
        }
    }

    private func apply(_ fetched: [Tracker]) {
        guard fetched != lastFetched else { return }
        lastFetched = fetched
        let changed = fetched.filter { trackers[$0.url] != nil && trackers[$0.url] != $0 }.map(\.url)
        trackers = Dictionary(fetched.map { ($0.url, $0) }, uniquingKeysWith: { _, new in new })
        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        snapshot.appendSections([0])
        var seen = Set<String>()
        snapshot.appendItems((fetched.filter { !$0.isPeerSource } + fetched.filter(\.isPeerSource)).map(\.url).filter { seen.insert($0).inserted })
        snapshot.reconfigureItems(changed)
        dataSource.apply(snapshot, animatingDifferences: false)
        contentUnavailableConfiguration = nil
    }

    private func reannounce() {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await store.perform(.reannounce([torrentHash]))
                ToastView.show("Reannounced", in: view)
                await refresh()
            } catch {
                presentError(error)
            }
        }
    }

    private static func status(of tracker: Tracker) -> (label: String, color: UIColor) {
        switch tracker.status {
        case 0: return ("Disabled", .systemGray)
        case 1: return ("Not contacted", .systemGray2)
        case 2: return ("Working", .systemGreen)
        case 3: return ("Updating", Theme.accent)
        case 4: return ("Not working", Theme.errorColor)
        case 5: return ("Tracker error", Theme.errorColor)
        case 6: return ("Unreachable", Theme.errorColor)
        default: return ("Unknown", .systemGray)
        }
    }

    private static func detail(of tracker: Tracker, status: String) -> String {
        var parts = [status]
        if tracker.numSeeds >= 0 { parts.append("\(tracker.numSeeds) seeds") }
        if tracker.numLeeches >= 0 { parts.append("\(tracker.numLeeches) peers") }
        if tracker.numDownloaded >= 0 { parts.append("\(tracker.numDownloaded) downloads") }
        if !tracker.msg.isEmpty { parts.append(tracker.msg) }
        return parts.joined(separator: " · ")
    }
}

extension TorrentTrackersViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint) -> UIContextMenuConfiguration? {
        guard let indexPath = indexPaths.first, let url = dataSource.itemIdentifier(for: indexPath) else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: [UIAction(title: "Copy URL", image: UIImage(systemName: "doc.on.doc")) { _ in
                UIPasteboard.general.string = url
            }])
        }
    }
}
