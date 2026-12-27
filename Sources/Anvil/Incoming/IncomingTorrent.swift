import Foundation
import UniformTypeIdentifiers

/// Magnet links and .torrent files handed to the app by another app or picked by the person.
struct IncomingTorrent {
    var links: [String] = []
    var attachments: [TorrentAttachment] = []

    static let fileType = UTType(importedAs: "org.bittorrent.torrent")
    private static let maximumFileBytes = 10 * 1024 * 1024

    var isEmpty: Bool { links.isEmpty && attachments.isEmpty }

    init(merging earlier: IncomingTorrent?, _ later: IncomingTorrent) {
        links = (earlier?.links ?? []) + later.links
        attachments = (earlier?.attachments ?? []) + later.attachments
    }

    init(urls: [URL]) {
        for url in urls {
            if url.scheme?.lowercased() == "magnet" {
                links.append(url.absoluteString)
            } else if url.isFileURL, let attachment = Self.consume(url) {
                attachments.append(attachment)
            }
        }
        AppLogger.info("Received \(links.count) links and \(attachments.count) files", .incoming)
    }

    /// Reads a handed-over file, then removes the copy iOS made so it doesn't pile up.
    private static func consume(_ url: URL) -> TorrentAttachment? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        defer { removeIfCopied(url) }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumFileBytes,
              let data = try? Data(contentsOf: url)
        else {
            AppLogger.error("Could not read \(url.lastPathComponent)", .incoming)
            return nil
        }
        return TorrentAttachment(filename: url.lastPathComponent, data: data)
    }

    private static func removeIfCopied(_ url: URL) {
        let path = url.resolvingSymlinksInPath().path
        let containers = [URL.documentsDirectory.appending(path: "Inbox"), URL.temporaryDirectory]
        if containers.contains(where: { path.hasPrefix($0.resolvingSymlinksInPath().path) }) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
