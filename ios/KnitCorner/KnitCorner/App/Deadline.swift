import Foundation
import Synchronization

/// Gives up on work that takes too long. Vision and the on-device language model can stall
/// (in the simulator, Vision's text recognition never answers at all), and a screen shouldn't
/// wait forever on them.
enum Deadline {
    struct Expired: Error {}

    /// The operation's result, or `Expired` after `seconds`. Whichever comes first wins: the
    /// result, the time limit, or the caller being cancelled (e.g. its sheet closed). The
    /// operation is cancelled when it loses.
    static func run<T: Sendable>(
        seconds: Double, _ operation: @escaping @MainActor @Sendable () async throws -> T
    ) async throws -> T {
        let race = Race<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                race.start(continuation)
                race.setWork(Task { @MainActor in
                    do {
                        race.finish(.success(try await operation()))
                    } catch {
                        race.finish(.failure(error))
                    }
                })
                Task {
                    try? await Task.sleep(for: .seconds(seconds))
                    race.finish(.failure(Expired()))
                }
            }
        } onCancel: {
            race.finish(.failure(CancellationError()))
        }
    }
}

/// Resumes the continuation exactly once, with the first outcome to arrive, and cancels the
/// work if anything else got there first.
private nonisolated final class Race<T: Sendable>: Sendable {
    private struct State {
        var continuation: CheckedContinuation<T, Error>?
        var work: Task<Void, Never>?
        var finished = false
        /// An outcome that arrived before `start` (e.g. cancelled before it began).
        var early: Result<T, Error>?
    }

    private let state = Mutex(State())

    func start(_ continuation: CheckedContinuation<T, Error>) {
        let early = state.withLock { s -> Result<T, Error>? in
            if let early = s.early { return early }
            s.continuation = continuation
            return nil
        }
        if let early { continuation.resume(with: early) }
    }

    func setWork(_ task: Task<Void, Never>) {
        let cancelNow = state.withLock { s -> Bool in
            s.work = task
            return s.finished
        }
        if cancelNow { task.cancel() }
    }

    func finish(_ outcome: Result<T, Error>) {
        let (continuation, work) = state.withLock { s -> (CheckedContinuation<T, Error>?, Task<Void, Never>?) in
            guard !s.finished else { return (nil, nil) }
            s.finished = true
            guard let c = s.continuation else {
                s.early = outcome
                return (nil, s.work)
            }
            s.continuation = nil
            return (c, s.work)
        }
        guard !(continuation == nil && work == nil) else { return }
        // Anything but the operation's own result means the work lost the race.
        if case .failure = outcome { work?.cancel() }
        continuation?.resume(with: outcome)
    }
}
