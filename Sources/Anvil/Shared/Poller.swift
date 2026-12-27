import Foundation

/// Repeats a fetch while a screen is visible.
@MainActor
final class Poller {
    private var task: Task<Void, Never>?

    func start(every interval: Duration = .seconds(3), _ work: @escaping @MainActor () async -> Void) {
        task?.cancel()
        task = Task {
            while !Task.isCancelled {
                await work()
                try? await Task.sleep(for: interval)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
