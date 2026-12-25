import Foundation
import os

/// 問 App Store 最多等幾秒，逾時回 nil。StoreKit 不理會取消，用 task group 會一直等到它回來，
/// 所以讓兩個各自跑的工作搶著回覆，先到的算數。
enum PlusTimeLimit {
    static let seconds: Double = 10

    static func answer<Value: Sendable>(
        _ work: @escaping @Sendable () async -> Value
    ) async -> Value? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Value?, Never>) in
            let reply = PlusFirstReply(continuation)
            Task {
                let value = await work()
                reply.send(value)
            }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                reply.send(nil)
            }
        }
    }
}

/// 只送出第一個回覆：同一個 continuation 回兩次會閃退。
private final class PlusFirstReply<Value: Sendable>: Sendable {
    private let slot: OSAllocatedUnfairLock<CheckedContinuation<Value?, Never>?>

    init(_ continuation: CheckedContinuation<Value?, Never>) {
        slot = OSAllocatedUnfairLock(initialState: continuation)
    }

    func send(_ value: Value?) {
        let waiting = slot.withLock { state -> CheckedContinuation<Value?, Never>? in
            let first = state
            state = nil
            return first
        }
        waiting?.resume(returning: value)
    }
}
