import Foundation
import XCTest

struct TestClockInstant: InstantProtocol {
    var offset: Swift.Duration = .zero

    func advanced(by duration: Swift.Duration) -> TestClockInstant {
        TestClockInstant(offset: offset + duration)
    }

    func duration(to other: TestClockInstant) -> Swift.Duration {
        other.offset - offset
    }

    static func < (lhs: TestClockInstant, rhs: TestClockInstant) -> Bool {
        lhs.offset < rhs.offset
    }
}

/// Virtual clock that returns immediately from `sleep(for:)` while recording requested delays.
final class ImmediateClock: Clock, @unchecked Sendable {
    typealias Duration = Swift.Duration
    typealias Instant = TestClockInstant

    private let lock = NSLock()
    private var _now = TestClockInstant()
    private var _sleptDurations: [Swift.Duration] = []

    var now: TestClockInstant { lock.withLock { _now } }
    var minimumResolution: Swift.Duration { .zero }
    var sleptDurations: [Swift.Duration] { lock.withLock { _sleptDurations } }

    func sleep(until deadline: TestClockInstant, tolerance: Swift.Duration?) async throws {
        try Task.checkCancellation()
        lock.withLock {
            let delta = _now.duration(to: deadline)
            _sleptDurations.append(delta)
            _now = deadline
        }
    }
}

/// Deterministic virtual clock whose sleepers remain suspended until `advance(by:)` passes their deadline.
final class ManualClock: Clock, @unchecked Sendable {
    typealias Duration = Swift.Duration
    typealias Instant = TestClockInstant

    private struct Waiter {
        let id: UUID
        let deadline: TestClockInstant
        let continuation: CheckedContinuation<Void, Error>
    }

    private let lock = NSLock()
    private var _now = TestClockInstant()
    private var waiters: [Waiter] = []
    private var _requestedDurations: [Swift.Duration] = []

    var now: TestClockInstant { lock.withLock { _now } }
    var minimumResolution: Swift.Duration { .zero }
    var requestedDurations: [Swift.Duration] { lock.withLock { _requestedDurations } }
    var pendingSleepCount: Int { lock.withLock { waiters.count } }

    func sleep(until deadline: TestClockInstant, tolerance: Swift.Duration?) async throws {
        try Task.checkCancellation()
        let waiterID = UUID()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let resumeImmediately: Bool = lock.withLock {
                    if Task.isCancelled { return true }
                    let delta = _now.duration(to: deadline)
                    _requestedDurations.append(delta)
                    if deadline <= _now { return true }
                    waiters.append(Waiter(id: waiterID, deadline: deadline, continuation: continuation))
                    return false
                }
                if resumeImmediately {
                    if Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        continuation.resume()
                    }
                }
            }
        } onCancel: {
            let cancelledWaiter: CheckedContinuation<Void, Error>? = lock.withLock {
                guard let index = waiters.firstIndex(where: { $0.id == waiterID }) else { return nil }
                return waiters.remove(at: index).continuation
            }
            cancelledWaiter?.resume(throwing: CancellationError())
        }
    }

    func waitForPendingSleep(
        expectedCount: Int = 1,
        maxAttempts: Int = 100,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        for _ in 0..<maxAttempts {
            if pendingSleepCount >= expectedCount { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("Expected \(expectedCount) pending sleep(s) on ManualClock.", file: file, line: line)
    }

    func advance(by duration: Swift.Duration) async {
        let ready: [CheckedContinuation<Void, Error>] = lock.withLock {
            _now = _now.advanced(by: duration)
            let due = waiters.filter { $0.deadline <= _now }.map(\.continuation)
            waiters.removeAll { $0.deadline <= _now }
            return due
        }
        ready.forEach { $0.resume() }
        await Task.yield()
    }
}
