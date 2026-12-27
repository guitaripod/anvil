import Foundation
import os

enum LogCategory: String, Sendable {
    case lifecycle, network, sync, actions, incoming
}

enum AppLogger {
    private static let subsystem = "com.guitaripod.anvil"
    private static let writer = LogFileWriter(
        directory: URL.libraryDirectory.appending(path: "Logs", directoryHint: .isDirectory),
        fileName: "anvil.log"
    )

    static var fileURLs: [URL] { writer.existingFileURLs() }

    static func info(_ message: String, _ category: LogCategory) {
        Logger(subsystem: subsystem, category: category.rawValue).info("\(message, privacy: .public)")
        writer.append(level: "info", category: category.rawValue, message: message)
    }

    static func error(_ message: String, _ category: LogCategory) {
        Logger(subsystem: subsystem, category: category.rawValue).error("\(message, privacy: .public)")
        writer.append(level: "error", category: category.rawValue, message: message)
    }
}
