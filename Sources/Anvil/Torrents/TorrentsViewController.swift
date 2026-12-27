import UIKit

final class TorrentsViewController: UIViewController {
    private let store: TorrentStore
    private lazy var actions = TorrentActions(store: store, host: self)
    private lazy var statusButton = TransferStatusButton { [weak self] in self?.toggleSpeedLimits() }

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>!
    private let filterBar = FilterChipsView()
    private var order = TorrentOrder.remembered
    private var category: String?
    private var searchText = ""
    private var rendered: [String: Torrent] = [:]
    #if targetEnvironment(simulator)
    private var followedRoute = false
    #endif

    private var filterBarHeight: NSLayoutConstraint!

    init(store: TorrentStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Torrents"
        view.backgroundColor = .systemBackground
        configureList()
        configureFilterBar()
        configureBars()
        observeChanges { [weak self] in self?.render() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(contentUnavailableConfiguration != nil, animated: animated)
    }

    private func configureList() {
        var list = UICollectionLayoutListConfiguration(appearance: .plain)
        list.separatorConfiguration.topSeparatorVisibility = .hidden
        list.separatorConfiguration.bottomSeparatorInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 0)
        list.leadingSwipeActionsConfigurationProvider = { [weak self] in self?.leadingSwipe(at: $0) }
        list.trailingSwipeActionsConfigurationProvider = { [weak self] in self?.trailingSwipe(at: $0) }

        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: UICollectionViewCompositionalLayout.list(using: list))
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.delegate = self
        collectionView.keyboardDismissMode = .onDrag
        collectionView.refreshControl = UIRefreshControl(frame: .zero, primaryAction: UIAction { [weak self] _ in
            self?.pullToRefresh()
        })
        view.addSubview(collectionView)
        setContentScrollView(collectionView)

        let registration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { [weak self] cell, _, hash in
            guard let torrent = self?.store.torrents[hash] else { return }
            cell.contentConfiguration = TorrentRowConfiguration(torrent: torrent)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { view, indexPath, hash in
            view.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: hash)
        }
    }

    private func configureFilterBar() {
        filterBar.translatesAutoresizingMaskIntoConstraints = false
        filterBar.onSelect = { [weak self] _ in
            self?.render()
            self?.scrollToTop()
        }
        view.addSubview(filterBar)
        filterBarHeight = filterBar.heightAnchor.constraint(equalToConstant: 0)
        sizeFilterBar()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: TorrentsViewController, _: UITraitCollection) in
            self.sizeFilterBar()
        }
        NSLayoutConstraint.activate([
            filterBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            filterBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            filterBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            filterBarHeight,
        ])
        if #available(iOS 26.0, *) {
            let edge = UIScrollEdgeElementContainerInteraction()
            edge.scrollView = collectionView
            edge.edge = .top
            filterBar.addInteraction(edge)
        } else {
            filterBar.backgroundColor = .systemBackground
        }
    }

    /// Keeps the floating filters and the list's inset as tall as the text size needs.
    private func sizeFilterBar() {
        let height = max(46, UIFontMetrics(forTextStyle: .footnote).scaledValue(for: 46, compatibleWith: traitCollection))
        filterBarHeight.constant = height
        collectionView.contentInset.top = height
        collectionView.verticalScrollIndicatorInsets.top = height
    }

    private func configureBars() {
        navigationItem.largeTitleDisplayMode = .always

        let search = UISearchController(searchResultsController: nil)
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Search"
        search.searchResultsUpdater = self
        navigationItem.searchController = search

        let settings = UIBarButtonItem(image: UIImage(systemName: "gearshape"), primaryAction: UIAction { [weak self] _ in
            self?.showSettings()
        })
        settings.accessibilityLabel = "Settings"
        navigationItem.leftBarButtonItem = settings

        let add = UIBarButtonItem(image: UIImage(systemName: "plus"), primaryAction: UIAction { [weak self] _ in
            self?.showAdd()
        })
        add.accessibilityLabel = "Add torrent"
        let sort = UIBarButtonItem(image: UIImage(systemName: "line.3.horizontal.decrease"), menu: makeListMenu())
        sort.accessibilityLabel = "Sort and filter"
        navigationItem.rightBarButtonItems = [add, sort]

        let status = UIBarButtonItem(customView: statusButton)
        if #available(iOS 26.0, *) {
            toolbarItems = [status, .flexibleSpace(), navigationItem.searchBarPlacementBarButtonItem]
        } else {
            toolbarItems = [.flexibleSpace(), status, .flexibleSpace()]
        }
    }

    private func render() {
        let all = Array(store.torrents.values)
        let inCategory = category.map { wanted in all.filter { $0.category == wanted } } ?? all
        let filter = filterBar.selected
        let needle = searchText.trimmingCharacters(in: .whitespaces)
        let visible = order.sorted(inCategory.filter {
            filter.includes($0) && (needle.isEmpty || $0.name.localizedStandardContains(needle))
        })

        filterBar.setCounts(Dictionary(uniqueKeysWithValues: TorrentFilter.allCases.map { filter in
            (filter, inCategory.count(where: filter.includes))
        }))
        statusButton.update(server: store.server, offline: isOffline)
        updateSubtitle(visible: visible.count, total: all.count)
        updateUnavailableState(isEmpty: visible.isEmpty)
        apply(visible)
        #if targetEnvironment(simulator)
        followSimulatorRoute()
        #endif
    }

    #if targetEnvironment(simulator)
    /// Opens the screen named by `ANVIL_ROUTE`, for screenshots. Never compiled into a device build.
    private func followSimulatorRoute() {
        let environment = ProcessInfo.processInfo.environment
        guard store.hasLoaded, !followedRoute, let route = environment["ANVIL_ROUTE"] else { return }
        followedRoute = true
        let wanted = environment["ANVIL_TORRENT"] ?? ""
        let torrent = store.torrents.values.first { $0.name.hasPrefix(wanted) }
        Task { [self] in
            try? await Task.sleep(for: .milliseconds(400))
            switch route {
            case "add": showAdd(IncomingTorrent(urls: [URL(string: "magnet:?xt=urn:btih:c12fe1c06bba254a9dc9f519b335aa7c1367a88a&dn=Cosmos+Laundromat")!]))
            case "settings": showSettings()
            case "detail", "files", "trackers":
                guard let torrent else { return }
                showDetail(of: torrent, animated: false)
                if route == "files" { navigationController?.pushViewController(TorrentFilesViewController(store: store, hash: torrent.hash), animated: false) }
                if route == "trackers" { navigationController?.pushViewController(TorrentTrackersViewController(store: store, hash: torrent.hash), animated: false) }
            default: break
            }
        }
    }
    #endif

    private func apply(_ visible: [Torrent]) {
        guard !collectionView.visibleCells.contains(where: { $0.configurationState.isSwiped }) else { return }
        let previous = dataSource.snapshot()
        let existing = Set(previous.itemIdentifiers)
        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        snapshot.appendSections([0])
        snapshot.appendItems(visible.map(\.hash))
        snapshot.reconfigureItems(visible.filter { existing.contains($0.hash) && rendered[$0.hash] != $0 }.map(\.hash))
        rendered = Dictionary(visible.map { ($0.hash, $0) }, uniquingKeysWith: { _, new in new })
        dataSource.apply(snapshot, animatingDifferences: view.window != nil && !existing.isEmpty)
    }

    private var isOffline: Bool {
        if case .offline = store.connection { return true }
        return false
    }

    private func updateSubtitle(visible: Int, total: Int) {
        guard #available(iOS 26.0, *) else { return }
        var parts: [String] = []
        if store.hasLoaded {
            parts.append(visible == total ? "\(total) torrents" : "\(visible) of \(total)")
            if let category { parts.append(category.isEmpty ? "No category" : category) }
            if let free = store.server.freeSpace { parts.append("\(Formatters.byteCount(free)) free") }
        }
        navigationItem.subtitle = parts.joined(separator: " · ")
    }

    private func updateUnavailableState(isEmpty: Bool) {
        let blocking = blockingState()
        contentUnavailableConfiguration = blocking
        filterBar.isHidden = blocking != nil
        navigationItem.rightBarButtonItems?.forEach { $0.isEnabled = blocking == nil }
        if navigationController?.topViewController == self {
            navigationController?.setToolbarHidden(blocking != nil, animated: false)
        }
        collectionView.backgroundView = blocking == nil && isEmpty ? UIContentUnavailableView(configuration: emptyState()) : nil
    }

    /// What covers the whole screen when there is no list to show: connecting, unreachable or signed out.
    private func blockingState() -> UIContentUnavailableConfiguration? {
        let host = store.api.session.baseURL.host() ?? "the server"
        switch store.connection {
        case .signedOut(let reason):
            return problem("person.crop.circle.badge.exclamationmark", "Signed out", reason, retry: "Sign In") { [weak self] in
                self?.changeServer()
            }
        case .offline(let reason) where !store.hasLoaded:
            var configuration = problem("wifi.exclamationmark", "Can't reach \(host)", reason, retry: "Try Again") { [weak self] in
                self?.store.refreshSoon()
            }
            configuration.secondaryButton = .plain()
            configuration.secondaryButton.title = "Change Server"
            configuration.secondaryButtonProperties.primaryAction = UIAction { [weak self] _ in self?.changeServer() }
            return configuration
        case .connecting where !store.hasLoaded:
            var configuration = UIContentUnavailableConfiguration.loading()
            configuration.text = "Connecting to \(host)"
            return configuration
        default:
            return nil
        }
    }

    private func problem(_ symbol: String, _ title: String, _ detail: String, retry: String, action: @escaping @MainActor () -> Void) -> UIContentUnavailableConfiguration {
        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: symbol)
        configuration.text = title
        configuration.secondaryText = detail
        configuration.button = .filled()
        configuration.button.title = retry
        configuration.buttonProperties.primaryAction = UIAction { _ in action() }
        return configuration
    }

    private func emptyState() -> UIContentUnavailableConfiguration {
        if !searchText.isEmpty {
            var configuration = UIContentUnavailableConfiguration.search()
            configuration.secondaryText = "Nothing matches “\(searchText)”."
            return configuration
        }
        var configuration = UIContentUnavailableConfiguration.empty()
        let filter = filterBar.selected
        configuration.image = UIImage(systemName: filter.symbol)
        configuration.text = filter == .all ? "No torrents" : "Nothing \(filter.title.lowercased())"
        if filter == .all && category == nil {
            configuration.secondaryText = "Add a magnet link or a .torrent file to get started."
            configuration.button = .filled()
            configuration.button.title = "Add Torrent"
            configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.showAdd() }
        }
        return configuration
    }

    private func makeListMenu() -> UIMenu {
        UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] completion in
            completion(self?.listMenuElements() ?? [])
        }])
    }

    private func listMenuElements() -> [UIMenuElement] {
        let keys = TorrentOrder.Key.allCases.map { key in
            UIAction(title: key.title, state: key == order.key ? .on : .off) { [weak self] _ in
                self?.reorder { $0.key = key }
            }
        }
        let directions = [("Ascending", "arrow.up", false), ("Descending", "arrow.down", true)].map { title, symbol, descending in
            UIAction(title: title, image: UIImage(systemName: symbol), state: order.descending == descending ? .on : .off) { [weak self] _ in
                self?.reorder { $0.descending = descending }
            }
        }
        var elements: [UIMenuElement] = [
            UIMenu(title: "Sort by", options: .displayInline, children: keys),
            UIMenu(options: .displayInline, children: directions),
        ]
        if !store.categories.isEmpty {
            let choices: [String?] = [nil, ""] + store.categories
            elements.append(UIMenu(title: "Category", image: UIImage(systemName: "tag"), children: choices.map { choice in
                let title = choice.map { $0.isEmpty ? "No category" : $0 } ?? "All categories"
                return UIAction(title: title, state: choice == category ? .on : .off) { [weak self] _ in
                    self?.category = choice
                    self?.render()
                    self?.scrollToTop()
                }
            }))
        }
        return elements
    }

    private func reorder(_ change: (inout TorrentOrder) -> Void) {
        change(&order)
        order.remember()
        render()
        scrollToTop()
    }

    private func scrollToTop() {
        collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: false)
    }

    private func pullToRefresh() {
        store.refreshSoon()
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            self?.collectionView.refreshControl?.endRefreshing()
        }
    }

    private func toggleSpeedLimits() {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await store.perform(.toggleAlternativeSpeedLimits)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } catch {
                presentError(error)
            }
        }
    }

    private func showSettings() {
        present(UINavigationController(rootViewController: SettingsViewController(store: store)), animated: true)
    }

    func showAdd(_ incoming: IncomingTorrent? = nil) {
        present(UINavigationController(rootViewController: AddTorrentViewController(store: store, incoming: incoming)), animated: true)
    }

    func showDetail(of torrent: Torrent, animated: Bool = true) {
        navigationController?.pushViewController(TorrentDetailViewController(store: store, torrent: torrent), animated: animated)
    }

    private func changeServer() {
        (view.window?.windowScene?.delegate as? SceneDelegate)?.signOut()
    }

    private func torrent(at indexPath: IndexPath) -> Torrent? {
        dataSource.itemIdentifier(for: indexPath).flatMap { store.torrents[$0] }
    }

    private func leadingSwipe(at indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let torrent = torrent(at: indexPath) else { return nil }
        let stopped = torrent.state.isStopped
        let action = UIContextualAction(style: .normal, title: stopped ? "Start" : "Stop") { [weak self] _, _, completion in
            completion(true)
            self?.actions.toggle(torrent)
        }
        action.image = UIImage(systemName: stopped ? "play.fill" : "pause.fill")
        action.backgroundColor = stopped ? Theme.uploadColor : Theme.checkingColor
        return UISwipeActionsConfiguration(actions: [action])
    }

    private func trailingSwipe(at indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let torrent = torrent(at: indexPath) else { return nil }
        let action = UIContextualAction(style: .normal, title: "Delete") { [weak self] _, source, completion in
            completion(true)
            self?.actions.confirmDelete(torrent, from: self?.collectionView.cellForItem(at: indexPath) ?? source)
        }
        action.image = UIImage(systemName: "trash.fill")
        action.backgroundColor = Theme.errorColor
        let configuration = UISwipeActionsConfiguration(actions: [action])
        configuration.performsFirstActionWithFullSwipe = false
        return configuration
    }
}

extension TorrentsViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        if let torrent = torrent(at: indexPath) { showDetail(of: torrent) }
    }

    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint) -> UIContextMenuConfiguration? {
        guard let indexPath = indexPaths.first, let torrent = torrent(at: indexPath) else { return nil }
        return UIContextMenuConfiguration(identifier: torrent.hash as NSString, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            return actions.menu(for: torrent, source: collectionView.cellForItem(at: indexPath) ?? collectionView)
        }
    }
}

extension TorrentsViewController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        let text = searchController.searchBar.text ?? ""
        guard text != searchText else { return }
        searchText = text
        render()
    }
}
