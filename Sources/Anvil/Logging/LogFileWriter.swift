import Foundation

/// Appends lines to a log file capped by size and age, keeping one previous file.
///
/// All mutable state is touched only on `queue`, which makes the class safe to share.
final class LogFileWriter: @unchecked Sendable {
    private let currentURL: URL
    private let previousURL: URL
    private let directory: URL
    private let maxBytes: Int
    private let rotateAfter: TimeInterval
    private let discardAfter: TimeInterval
    private let queue = DispatchQueue(label: "com.guitaripod.anvil.log", qos: .utility)

    init(
        directory: URL,
        fileName: String,
        maxBytes: Int = 512 * 1024,
        rotateAfter: TimeInterval = 7 * 86_400,
        discardAfter: TimeInterval = 14 * 86_400
    ) {
        self.directory = directory
        self.maxBytes = maxBytes
        self.rotateAfter = rotateAfter
        self.discardAfter = discardAfter
        currentURL = directory.appending(path: fileName)
        previousURL = directory.appending(path: "previous-" + fileName)
    }

    func append(level: String, category: String, message: String) {
        let date = Date()
        queue.async { [self] in
            prune(now: date)
            let escaped = message.replacingOccurrences(of: "\n", with: "\\n")
            write("\(date.ISO8601Format()) [\(level)] [\(category)] \(escaped)\n")
        }
    }

    func existingFileURLs() -> [URL] {
        queue.sync {
            [currentURL, previousURL].filter { FileManager.default.fileExists(atPath: $0.path) }
        }
    }

    private func prune(now: Date) {
        let manager = FileManager.default
        if let attributes = try? manager.attributesOfItem(atPath: currentURL.path) {
            let size = attributes[.size] as? Int ?? 0
            let created = attributes[.creationDate] as? Date ?? now
            if size >= maxBytes || now.timeIntervalSince(created) >= rotateAfter {
                try? manager.removeItem(at: previousURL)
                try? manager.moveItem(at: currentURL, to: previousURL)
            }
        }
        if let attributes = try? manager.attributesOfItem(atPath: previousURL.path),
           let modified = attributes[.modificationDate] as? Date,
           now.timeIntervalSince(modified) >= discardAfter {
            try? manager.removeItem(at: previousURL)
        }
    }

    private func write(_ line: String) {
        let manager = FileManager.default
        if !manager.fileExists(atPath: currentURL.path) {
            try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
            manager.createFile(atPath: currentURL.path, contents: nil, attributes: [.creationDate: Date()])
        }
        guard let handle = try? FileHandle(forWritingTo: currentURL) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(line.utf8))
    }
}
