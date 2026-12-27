import UIKit

final class TorrentFilesViewController: UIViewController {
    private static let priorities: [(title: String, value: Int)] = [("Skip", 0), ("Normal", 1), ("High", 6), ("Maximum", 7)]

    private let store: TorrentStore
    private let torrentHash: String
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, Int>!
    private var files: [Int: TorrentFile] = [:]
    private var hasLoaded = false
    private var lastFetched: [TorrentFile] = []
    private let poller = Poller()

    init(store: TorrentStore, hash: String) {
        self.store = store
        torrentHash = hash
        super.init(nibName: nil, bundle: nil)
        title = "Files"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never
        contentUnavailableConfiguration = UIContentUnavailableConfiguration.loading()

        let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .insetGrouped))
        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.allowsSelection = false
        view.addSubview(collectionView)

        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, Int> { [weak self] cell, _, index in
            guard let self, let file = files[index] else { return }
            configure(cell, with: file)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { view, indexPath, index in
            view.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: index)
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

    private func configure(_ cell: UICollectionViewListCell, with file: TorrentFile) {
        var content = UIListContentConfiguration.subtitleCell()
        content.text = (file.name as NSString).lastPathComponent
        content.textProperties.font = Theme.font(.subheadline, weight: .medium)
        content.textProperties.numberOfLines = 3
        content.textProperties.lineBreakMode = .byTruncatingMiddle
        let complete = file.progress >= 1
        content.secondaryText = Self.detail(of: file)
        content.secondaryTextProperties.color = .secondaryLabel
        content.image = UIImage(systemName: file.priority == 0 ? "minus.circle" : complete ? "checkmark.circle.fill" : "circle.dotted")
        content.imageProperties.tintColor = file.priority == 0 ? .tertiaryLabel : complete ? Theme.uploadColor : Theme.accent
        cell.contentConfiguration = content
        cell.accessories = [.popUpMenu(priorityMenu(for: file))]
    }

    /// Progress and size, then the priority when it isn't normal and the folder inside the torrent.
    private static func detail(of file: TorrentFile) -> String {
        let size = Formatters.byteCount(file.size)
        var parts = [file.progress >= 1 ? size : "\(Formatters.percent(file.progress)) of \(size)"]
        if file.priority != 1 {
            parts.append(priorities.first { $0.value == file.priority }?.title ?? "Mixed")
        }
        let folder = file.name.split(separator: "/").dropFirst().dropLast().joined(separator: "/")
        if !folder.isEmpty { parts.append(folder) }
        return parts.joined(separator: " · ")
    }

    private func priorityMenu(for file: TorrentFile) -> UIMenu {
        UIMenu(title: "Priority", options: .singleSelection, children: Self.priorities.map { priority in
            UIAction(title: priority.title, state: file.priority == priority.value ? .on : .off) { [weak self] _ in
                self?.setPriority(priority.value, of: file.index)
            }
        })
    }

    private func setPriority(_ priority: Int, of index: Int) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await store.perform(.filePriority(hash: torrentHash, index: index, priority: priority))
                await refresh()
            } catch {
                presentError(error)
            }
        }
    }

    private func refresh() async {
        do {
            let fetched = try await store.api.decode([TorrentFile].self, from: .files(hash: torrentHash))
            apply(fetched)
        } catch is CancellationError {
            return
        } catch {
            AppLogger.error("Files refresh failed: \(error.localizedDescription)", .network)
            if !hasLoaded { showProblem(error.localizedDescription) }
        }
    }

    func apply(_ fetched: [TorrentFile]) {
        guard !hasLoaded || fetched != lastFetched else { return }
        lastFetched = fetched
        let changed = fetched.filter { files[$0.index] != nil && files[$0.index] != $0 }.map(\.index)
        files = Dictionary(fetched.map { ($0.index, $0) }, uniquingKeysWith: { _, new in new })
        var snapshot = NSDiffableDataSourceSnapshot<Int, Int>()
        snapshot.appendSections([0])
        snapshot.appendItems(fetched.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }.map(\.index))
        snapshot.reconfigureItems(changed)
        dataSource.apply(snapshot, animatingDifferences: false)
        hasLoaded = true
        if fetched.isEmpty {
            showProblem("The file list appears once the torrent's metadata arrives.")
        } else {
            contentUnavailableConfiguration = nil
        }
    }

    private func showProblem(_ detail: String) {
        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: "doc.on.doc")
        configuration.text = "No files yet"
        configuration.secondaryText = detail
        contentUnavailableConfiguration = configuration
    }
}
