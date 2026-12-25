import Foundation
import os

/// 手機時間跟伺服器差幾秒。伺服器說不準時記下來，之後的請求都照著加。只記在記憶體。
final class ServerClock: Sendable {
    private let offsetSeconds = OSAllocatedUnfairLock<Double>(initialState: 0)

    func correct(serverSeconds: Double, now: Date = .now) {
        let offset = serverSeconds - now.timeIntervalSince1970
        offsetSeconds.withLock { $0 = offset }
    }

    func seconds(now: Date = .now) -> Int {
        let offset = offsetSeconds.withLock { $0 }
        return Int((now.timeIntervalSince1970 + offset).rounded(.down))
    }
}
