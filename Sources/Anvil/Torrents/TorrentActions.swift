import UIKit

/// The commands a torrent offers, shared by the list and the detail screen.
@MainActor
struct TorrentActions {
    let store: TorrentStore
    weak var host: UIViewController?

    func toggle(_ torrent: Torrent) {
        run { try await store.perform(torrent.state.isStopped ? .start([torrent.hash]) : .stop([torrent.hash])) }
    }

    func toggleForceStart(_ torrent: Torrent) {
        run { try await store.perform(.forceStart([torrent.hash], !torrent.forceStart)) }
    }

    func recheck(_ torrent: Torrent) {
        run(confirmation: "Rechecking") { try await store.perform(.recheck([torrent.hash])) }
    }

    func reannounce(_ torrent: Torrent) {
        run(confirmation: "Reannounced") { try await store.perform(.reannounce([torrent.hash])) }
    }

    func copyMagnet(_ torrent: Torrent) {
        UIPasteboard.general.string = torrent.magnetUri
        if let view = host?.view { ToastView.show("Magnet link copied", in: view) }
    }

    func shareMagnet(_ torrent: Torrent, from source: UIPopoverPresentationControllerSourceItem) {
        let sheet = UIActivityViewController(activityItems: [torrent.magnetUri], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceItem = source
        host?.present(sheet, animated: true)
    }

    func rename(_ torrent: Torrent) {
        host?.promptForText(title: "Rename", initial: torrent.name, confirm: "Rename") { name in
            run { try await store.perform(.rename(hash: torrent.hash, name: name)) }
        }
    }

    func move(_ torrent: Torrent) {
        host?.promptForText(title: "Move", message: "Folder on the server", initial: torrent.savePath, confirm: "Move") { path in
            run(confirmation: "Moving") { try await store.perform(.setLocation([torrent.hash], path)) }
        }
    }

    func setCategory(_ torrent: Torrent, _ category: String) {
        run { try await store.perform(.setCategory([torrent.hash], category)) }
    }

    func confirmDelete(_ torrent: Torrent, from source: UIPopoverPresentationControllerSourceItem, then completion: (() -> Void)? = nil) {
        let alert = UIAlertController(title: "Delete torrent?", message: torrent.name, preferredStyle: .actionSheet)
        for (title, deleteFiles) in [("Remove, keep files", false), ("Remove and delete files", true)] {
            alert.addAction(UIAlertAction(title: title, style: deleteFiles ? .destructive : .default) { _ in
                run(confirmation: "Removed") {
                    try await store.delete([torrent.hash], deleteFiles: deleteFiles)
                    completion?()
                }
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.popoverPresentationController?.sourceItem = source
        host?.present(alert, animated: true)
    }

    func menu(for torrent: Torrent, source: UIPopoverPresentationControllerSourceItem) -> UIMenu {
        let primary = [
            action(torrent.state.isStopped ? "Start" : "Stop", torrent.state.isStopped ? "play.fill" : "pause.fill") { toggle(torrent) },
            action(torrent.forceStart ? "Stop forcing" : "Force start", "bolt.fill") { toggleForceStart(torrent) },
        ]
        let upkeep = [
            action("Force recheck", "checkmark.shield") { recheck(torrent) },
            action("Reannounce", "antenna.radiowaves.left.and.right") { reannounce(torrent) },
        ]
        let organise = [
            action("Rename…", "pencil") { rename(torrent) },
            action("Move…", "folder") { move(torrent) },
            categoryMenu(for: torrent),
        ]
        let magnet = torrent.magnetUri.isEmpty ? [] : [
            action("Copy magnet link", "link") { copyMagnet(torrent) },
            action("Share magnet link", "square.and.arrow.up") { shareMagnet(torrent, from: source) },
        ]
        let delete = UIAction(title: "Delete…", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
            confirmDelete(torrent, from: source)
        }
        return UIMenu(children: [primary, upkeep, organise, magnet, [delete]].map {
            UIMenu(options: .displayInline, children: $0)
        })
    }

    private func categoryMenu(for torrent: Torrent) -> UIMenu {
        let choices = [""] + store.categories
        return UIMenu(title: "Category", image: UIImage(systemName: "tag"), children: choices.map { category in
            UIAction(title: category.isEmpty ? "None" : category, state: torrent.category == category ? .on : .off) { _ in
                setCategory(torrent, category)
            }
        })
    }

    private func action(_ title: String, _ symbol: String, _ handler: @escaping @MainActor () -> Void) -> UIAction {
        UIAction(title: title, image: UIImage(systemName: symbol)) { _ in handler() }
    }

    private func run(confirmation: String? = nil, _ operation: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await operation()
                if let confirmation, let view = host?.navigationController?.view ?? host?.view {
                    ToastView.show(confirmation, in: view)
                } else {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
            } catch {
                host?.presentError(error)
            }
        }
    }
}
