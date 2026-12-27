import UIKit

final class SettingsViewController: UIViewController {
    private enum Section: Int, CaseIterable {
        case server, session, allTime, app, signOut

        var header: String? {
            switch self {
            case .server: return "Server"
            case .session: return "This session"
            case .allTime: return "All time"
            case .app: return "Anvil"
            case .signOut: return nil
            }
        }
    }

    private enum Item: Hashable {
        case address, username, status, version, apiVersion
        case sessionDownloaded, sessionUploaded, connections, dhtNodes, freeSpace
        case totalDownloaded, totalUploaded, ratio
        case shareLog, appVersion, signOut
    }

    private let store: TorrentStore
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, Item>!
    private var version: String?
    private var shown: [Item: String] = [:]
    private var apiVersion: String?

    init(store: TorrentStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        configureList()
        observeChanges { [weak self] in self?.render() }
        loadVersions()
    }

    private func configureList() {
        var list = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        list.headerMode = .supplementary
        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: UICollectionViewCompositionalLayout.list(using: list))
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.delegate = self
        view.addSubview(collectionView)

        let row = UICollectionView.CellRegistration<UICollectionViewListCell, Item> { [weak self] cell, _, item in
            self?.configure(cell, for: item)
        }
        let header = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(elementKind: UICollectionView.elementKindSectionHeader) { view, _, indexPath in
            var content = UIListContentConfiguration.groupedHeader()
            content.text = Section(rawValue: indexPath.section)?.header
            view.contentConfiguration = content
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { view, indexPath, item in
            view.dequeueConfiguredReusableCell(using: row, for: indexPath, item: item)
        }
        dataSource.supplementaryViewProvider = { view, _, indexPath in
            view.dequeueConfiguredReusableSupplementary(using: header, for: indexPath)
        }
    }

    private func configure(_ cell: UICollectionViewListCell, for item: Item) {
        var content = UIListContentConfiguration.valueCell()
        cell.accessories = []
        let (title, value) = text(for: item)
        content.text = title
        content.secondaryText = value
        switch item {
        case .shareLog:
            content = .cell()
            content.text = title
            content.textProperties.color = .tintColor
        case .signOut:
            content = .cell()
            content.text = title
            content.textProperties.color = .systemRed
            content.textProperties.alignment = .center
        default:
            break
        }
        cell.contentConfiguration = content
    }

    private func text(for item: Item) -> (String, String?) {
        let server = store.server
        let dash = "—"
        switch item {
        case .address: return ("Address", store.api.session.baseURL.absoluteString)
        case .username: return ("Username", store.api.session.username)
        case .status: return ("Status", statusText)
        case .version: return ("qBittorrent", version ?? dash)
        case .apiVersion: return ("Web API", apiVersion ?? dash)
        case .sessionDownloaded: return ("Downloaded", Formatters.byteCount(server.sessionDownloaded))
        case .sessionUploaded: return ("Uploaded", Formatters.byteCount(server.sessionUploaded))
        case .connections: return ("Peer connections", server.peerConnections.map(String.init) ?? dash)
        case .dhtNodes: return ("DHT nodes", "\(server.dhtNodes)")
        case .freeSpace: return ("Free space", server.freeSpace.map(Formatters.byteCount) ?? dash)
        case .totalDownloaded: return ("Downloaded", server.allTimeDownloaded.map(Formatters.byteCount) ?? dash)
        case .totalUploaded: return ("Uploaded", server.allTimeUploaded.map(Formatters.byteCount) ?? dash)
        case .ratio: return ("Ratio", server.globalRatio ?? dash)
        case .shareLog: return ("Share diagnostics log", nil)
        case .appVersion: return ("Version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        case .signOut: return ("Sign Out", nil)
        }
    }

    private var statusText: String {
        switch store.connection {
        case .connecting: return "Connecting"
        case .offline: return "Offline"
        case .signedOut: return "Signed out"
        case .online:
            switch store.server.connectionStatus {
            case "firewalled": return "Firewalled"
            case "disconnected": return "Not connected to peers"
            default: return "Connected"
            }
        }
    }

    func render() {
        var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
        snapshot.appendSections(Section.allCases)
        var server: [Item] = [.address, .status, .version, .apiVersion]
        if !store.api.session.username.isEmpty { server.insert(.username, at: 1) }
        snapshot.appendItems(server, toSection: .server)
        snapshot.appendItems([.sessionDownloaded, .sessionUploaded, .connections, .dhtNodes, .freeSpace], toSection: .session)
        snapshot.appendItems([.totalDownloaded, .totalUploaded, .ratio], toSection: .allTime)
        snapshot.appendItems([.shareLog, .appVersion], toSection: .app)
        snapshot.appendItems([.signOut], toSection: .signOut)
        let current = Dictionary(uniqueKeysWithValues: snapshot.itemIdentifiers.map { ($0, text(for: $0).1 ?? "") })
        let changed = snapshot.itemIdentifiers.filter { item in shown[item].map { $0 != current[item] } ?? false }
        let restructured = Set(current.keys) != Set(shown.keys)
        shown = current
        guard restructured || !changed.isEmpty else { return }
        var applied = restructured ? snapshot : dataSource.snapshot()
        applied.reconfigureItems(changed)
        dataSource.apply(applied, animatingDifferences: false)
    }

    private func loadVersions() {
        Task { [weak self] in
            guard let self else { return }
            version = try? await store.api.string(.version)
            apiVersion = try? await store.api.string(.apiVersion)
            render()
        }
    }

    private func shareLog(from source: UIView) {
        let sheet = UIActivityViewController(activityItems: AppLogger.fileURLs, applicationActivities: nil)
        sheet.popoverPresentationController?.sourceItem = source
        present(sheet, animated: true)
    }

    private func confirmSignOut(from source: UIView) {
        let alert = UIAlertController(title: "Sign out?", message: "You'll need your server address and password to sign in again.", preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Sign Out", style: .destructive) { [weak self] _ in
            (self?.view.window?.windowScene?.delegate as? SceneDelegate)?.signOut()
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.popoverPresentationController?.sourceItem = source
        present(alert, animated: true)
    }
}

extension SettingsViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        switch dataSource.itemIdentifier(for: indexPath) {
        case .address, .shareLog, .signOut: return true
        default: return false
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        let source = collectionView.cellForItem(at: indexPath) ?? collectionView
        switch dataSource.itemIdentifier(for: indexPath) {
        case .address:
            UIPasteboard.general.string = store.api.session.baseURL.absoluteString
            ToastView.show("Address copied", in: view)
        case .shareLog:
            shareLog(from: source)
        case .signOut:
            confirmSignOut(from: source)
        default:
            break
        }
    }
}
