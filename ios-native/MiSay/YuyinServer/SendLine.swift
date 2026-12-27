import Foundation
import os

/// 一次只放一個請求進去簽名、送出，照先來後到。
/// 伺服器用簽章裡的計數器擋重放，計數器小的晚到就不收，所以簽名和送出不能交錯。
/// 正文送完就放下一個，不等回覆：改寫要等好幾分鐘，等回來才放，排在後面的整理會全部卡住。
final class SendLine: Sendable {
    private struct Waiter {
        let id: UUID
        let turn: CheckedContinuation<Void, Error>
    }

    private struct Line {
        var isOccupied = false
        var waiting: [Waiter] = []
    }

    private enum Arrival {
        case enters
        case waits
        case leaves
    }

    private let line = OSAllocatedUnfairLock(initialState: Line())

    var waitingCount: Int {
        line.withLock { $0.waiting.count }
    }

    /// 輪到了才回來。等的時候被取消就丟 `CancellationError`，馬上離開。
    func enter() async throws -> SendTurn {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (turn: CheckedContinuation<Void, Error>) in
                switch arrive(Waiter(id: id, turn: turn)) {
                case .enters:
                    turn.resume()
                case .leaves:
                    turn.resume(throwing: CancellationError())
                case .waits:
                    break
                }
            }
        } onCancel: {
            drop(id)
        }
        return SendTurn { [self] in advance() }
    }

    /// 取消可能比排進來早一步，那時 `drop` 找不到人；所以在鎖裡再看一次，不然會永遠等下去。
    private func arrive(_ waiter: Waiter) -> Arrival {
        line.withLock { line in
            if Task.isCancelled {
                return .leaves
            }
            guard line.isOccupied else {
                line.isOccupied = true
                return .enters
            }
            line.waiting.append(waiter)
            return .waits
        }
    }

    private func drop(_ id: UUID) {
        let waiter: Waiter? = line.withLock { line in
            guard let index = line.waiting.firstIndex(where: { $0.id == id }) else {
                return nil
            }
            return line.waiting.remove(at: index)
        }
        waiter?.turn.resume(throwing: CancellationError())
    }

    /// 位子直接交給下一個，中間不會有人插隊。
    private func advance() {
        let next: Waiter? = line.withLock { line in
            guard !line.waiting.isEmpty else {
                line.isOccupied = false
                return nil
            }
            return line.waiting.removeFirst()
        }
        next?.turn.resume()
    }
}

/// 輪到的那個位子。正文送完、請求結束都會叫 `end`，只有第一次算；放兩次會讓兩個請求同時簽名。
final class SendTurn: Sendable {
    private let isEnded = OSAllocatedUnfairLock(initialState: false)
    private let onEnd: @Sendable () -> Void

    init(onEnd: @escaping @Sendable () -> Void) {
        self.onEnd = onEnd
    }

    /// 最後一道：萬一哪條路忘了放，位子跟著東西一起消失，隊伍不會卡死。
    deinit {
        end()
    }

    /// 回這次是不是真的放掉的那一次。
    @discardableResult
    func end() -> Bool {
        let isFirst = isEnded.withLock { isEnded in
            let wasEnded = isEnded
            isEnded = true
            return !wasEnded
        }
        if isFirst {
            onEnd()
        }
        return isFirst
    }
}
