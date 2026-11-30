import Foundation
import Synchronization

/// Gives up on work that takes too long. Vision and the on-device language model can stall
/// (in the simulator, Vision's text recognition never answers at all), and a screen shouldn't
/// wait forever on them.
enum Deadline {
    struct Expired: Error {}

    /// The operation's result, or `Expired` after `seconds`. The operation is cancelled when time runs out.
    static func run<T: Sendable>(
        seconds: Double, _ operation: @escaping @MainActor @Sendable () async throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let gate = Gate()
            let work = Task { @MainActor in
                do {
                    let value = try await operation()
                    if gate.claim() { continuation.resume(returning: value) }
                } catch {
                    if gate.claim() { continuation.resume(throwing: error) }
                }
            }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                if gate.claim() {
                    work.cancel()
                    continuation.resume(throwing: Expired())
                }
            }
        }
    }
}

/// Lets exactly one of the two racing tasks resume the continuation.
private nonisolated final class Gate: Sendable {
    private let isOpen = Mutex(true)

    func claim() -> Bool {
        isOpen.withLock { open in
            defer { open = false }
            return open
        }
    }
}
