import UIKit

final class TorrentDetailViewController: UIViewController {
    private enum Section: Int, CaseIterable {
        case summary, controls, content, transfer, about
    }

    private enum Item: Hashable {
        case summary, controls, files, trackers
        case field(Field)
    }

    private enum Field: CaseIterable {
        case size, downloaded, uploaded, ratio, seeds, peers
        case category, added, completed, lastActive, activeFor, pieces, savePath, hash, isPrivate, comment

        var label: String {
            switch self {
            case .size: return "Size"
            case .downloaded: return "Downloaded"
            case .uploaded: return "Uploaded"
            case .ratio: return "Ratio"
            case .seeds: return "Seeds"
            case .peers: return "Peers"
            case .category: return "Category"
            case .added: return "Added"
            case .completed: return "Completed"
            case .lastActive: return "Last active"
            case .activeFor: return "Active for"
            case .pieces: return "Pieces"
            case .savePath: return "Save path"
            case .hash: return "Info hash"
            case .isPrivate: return "Private"
            case .comment: return "Comment"
            }
        }

        static let transfer: [Field] = [.size, .downloaded, .uploaded, .ratio, .seeds, .peers]
        static let about: [Field] = [.category, .added, .completed, .lastActive, .activeFor, .pieces, .savePath, .hash, .isPrivate, .comment]

        /// Nil when the torrent has nothing to say for this row, which hides it.
        func value(for torrent: Torrent) -> String? {
            switch self {
            case .size: return Formatters.byteCount(torrent.size)
            case .downloaded: return Formatters.byteCount(torrent.downloaded)
            case .uploaded: return Formatters.byteCount(torrent.uploaded)
            case .ratio: return Formatters.ratio(torrent.ratio)
            case .seeds: return "\(torrent.numSeeds) of \(torrent.numComplete)"
            case .peers: return "\(torrent.numLeechs) of \(torrent.numIncomplete)"
            case .category: return torrent.category.isEmpty ? nil : torrent.category
            case .added: return Formatters.absoluteDate(torrent.addedOn)
            case .completed: return torrent.isComplete && torrent.completionOn > 0 ? Formatters.absoluteDate(torrent.completionOn) : nil
            case .lastActive: return Formatters.relativeDate(torrent.lastActivity)
            case .activeFor: return Formatters.duration(torrent.timeActive)
            case .pieces:
                guard let have = torrent.piecesHave, let total = torrent.piecesNum, let size = torrent.pieceSize, total > 0 else { return nil }
                return "\(have) of \(total) × \(Formatters.byteCount(size))"
            case .savePath: return torrent.savePath
            case .hash: return torrent.hash
            case .isPrivate: return torrent.isPrivate ? "Yes" : nil
            case .comment: return torrent.comment.isEmpty ? nil : torrent.comment
            }
        }
    }

    private let store: TorrentStore
    private var torrent: Torrent
    private lazy var actions = TorrentActions(store: store, host: self)
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, Item>!
    private var shown: [Item: String] = [:]
    private var isCovered = false
    private var moreButton: UIBarButtonItem!

    init(store: TorrentStore, torrent: Torrent) {
        self.store = store
        self.torrent = torrent
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never
        moreButton = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: UIMenu(children: [
            UIDeferredMenuElement.uncached { [weak self] completion in
                guard let self else { return completion([]) }
                completion(actions.menu(for: torrent, source: moreButton).children)
            },
        ]))
        moreButton.accessibilityLabel = "More actions"
        navigationItem.rightBarButtonItem = moreButton
        configureList()
        observeChanges { [weak self] in self?.render() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isCovered = false
        if dataSource != nil { render() }
        navigationController?.setToolbarHidden(true, animated: animated)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        isCovered = true
    }

    private func configureList() {
        let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .insetGrouped))
        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.delegate = self
        view.addSubview(collectionView)

        let summary = UICollectionView.CellRegistration<UICollectionViewListCell, Item> { [weak self] cell, _, _ in
            guard let self else { return }
            cell.contentConfiguration = TorrentSummaryConfiguration(torrent: torrent)
        }
        let controls = UICollectionView.CellRegistration<UICollectionViewListCell, Item> { [weak self] cell, _, _ in
            guard let self else { return }
            cell.contentConfiguration = TorrentControlsConfiguration(
                isStopped: torrent.state.isStopped,
                isForced: torrent.forceStart,
                toggle: { [weak self] in self.map { $0.actions.toggle($0.torrent) } },
                force: { [weak self] in self.map { $0.actions.toggleForceStart($0.torrent) } }
            )
            cell.backgroundConfiguration = .clear()
        }
        let row = UICollectionView.CellRegistration<UICollectionViewListCell, Item> { [weak self] cell, _, item in
            self?.configure(cell, for: item)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { view, indexPath, item in
            let registration = switch item {
            case .summary: summary
            case .controls: controls
            default: row
            }
            return view.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: item)
        }
    }

    private func configure(_ cell: UICollectionViewListCell, for item: Item) {
        var content = UIListContentConfiguration.valueCell()
        cell.accessories = []
        switch item {
        case .summary, .controls:
            return
        case .files:
            content.text = "Files"
            content.image = UIImage(systemName: "doc.on.doc")
            cell.accessories = [.disclosureIndicator()]
        case .trackers:
            content.text = "Trackers"
            content.secondaryText = torrent.trackersCount.map(String.init)
            content.image = UIImage(systemName: "antenna.radiowaves.left.and.right")
            cell.accessories = [.disclosureIndicator()]
        case .field(let field):
            content.text = field.label
            content.secondaryText = field.value(for: torrent)
            content.prefersSideBySideTextAndSecondaryText = field != .hash && field != .savePath && field != .comment
            if !content.prefersSideBySideTextAndSecondaryText {
                content.textToSecondaryTextVerticalPadding = 4
                content.secondaryTextProperties.font = .preferredFont(forTextStyle: .footnote)
            }
        }
        cell.contentConfiguration = content
    }

    func render() {
        let latest = store.torrents[torrent.hash]
        if let latest {
            torrent = latest
        } else if store.hasLoaded, store.connection == .online {
            leave()
            return
        }
        guard !isCovered else { return }

        let transfer = Field.transfer.filter { $0.value(for: torrent) != nil }.map(Item.field)
        let about = Field.about.filter { $0.value(for: torrent) != nil }.map(Item.field)
        let items = [Item.summary, .controls, .files, .trackers] + transfer + about
        let current = Dictionary(uniqueKeysWithValues: items.map { ($0, appearance(of: $0)) })
        let changed = items.filter { item in shown[item].map { $0 != current[item] } ?? false }
        let restructured = Set(current.keys) != Set(shown.keys)
        shown = current
        guard restructured || !changed.isEmpty else { return }

        var snapshot: NSDiffableDataSourceSnapshot<Section, Item>
        if restructured {
            snapshot = NSDiffableDataSourceSnapshot()
            snapshot.appendSections(Section.allCases)
            snapshot.appendItems([.summary], toSection: .summary)
            snapshot.appendItems([.controls], toSection: .controls)
            snapshot.appendItems([.files, .trackers], toSection: .content)
            snapshot.appendItems(transfer, toSection: .transfer)
            snapshot.appendItems(about, toSection: .about)
        } else {
            snapshot = dataSource.snapshot()
        }
        snapshot.reconfigureItems(changed)
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    /// Everything a row draws, so an unchanged row is left alone.
    private func appearance(of item: Item) -> String {
        switch item {
        case .summary:
            return "\(torrent.name) \(torrent.state) \(torrent.progress) \(torrent.dlspeed) \(torrent.upspeed) \(torrent.eta)"
        case .controls: return "\(torrent.state.isStopped) \(torrent.forceStart)"
        case .files: return ""
        case .trackers: return torrent.trackersCount.map(String.init) ?? ""
        case .field(let field): return field.value(for: torrent) ?? ""
        }
    }

    /// Returns to the list once the torrent no longer exists on the server.
    private func leave() {
        guard let navigationController, let index = navigationController.viewControllers.firstIndex(of: self), index > 0 else { return }
        navigationController.popToViewController(navigationController.viewControllers[index - 1], animated: true)
    }
}

extension TorrentDetailViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        switch dataSource.itemIdentifier(for: indexPath) {
        case .files, .trackers: return true
        default: return false
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        switch dataSource.itemIdentifier(for: indexPath) {
        case .files:
            navigationController?.pushViewController(TorrentFilesViewController(store: store, hash: torrent.hash), animated: true)
        case .trackers:
            navigationController?.pushViewController(TorrentTrackersViewController(store: store, hash: torrent.hash), animated: true)
        default:
            break
        }
    }

    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint) -> UIContextMenuConfiguration? {
        guard let indexPath = indexPaths.first,
              case .field(let field) = dataSource.itemIdentifier(for: indexPath),
              let value = field.value(for: torrent)
        else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: [UIAction(title: "Copy", image: UIImage(systemName: "doc.on.doc")) { _ in
                UIPasteboard.general.string = value
            }])
        }
    }
}
