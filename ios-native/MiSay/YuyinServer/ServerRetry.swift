import Foundation

/// 等多久再送。只有測試會換掉，才不用真的等。
struct ServerPace {
    static let standard = ServerPace(retryBaseSeconds: 2, busySeconds: 5)

    /// 斷線、AI 忙：第一次等這麼久，每次加倍。
    let retryBaseSeconds: Double
    /// 上一次還在做：每隔這麼久問一次。
    let busySeconds: Double
}

/// 芋音伺服器說不行、或沒收到回覆之後，要不要再送、怎麼再送。只做決定，不碰網路也不碰金鑰。
/// 表在 app-servers 的「手機要接的」：收到錯誤怎麼做。重送一律沿用同一個 `request_id`，時間和簽名重做。
struct ServerRetry {
    enum Step: Equatable {
        /// 用同一把金鑰重簽，馬上再送。
        case resend
        case wait(seconds: Double)
        /// 丟掉這把金鑰，重新註冊再送。
        case newKey
        /// 手機時間不準：照伺服器的時間（秒）補正再送。
        case fixClock(serverSeconds: Double)
        /// 手機可能買了、伺服器說沒有：重拿一次交易，真的不一樣才再送。
        case checkPurchase
        case stop
    }

    /// 斷線、逾時、AI 忙共用這個上限，連第一次算。
    static let maxAttempts = 3
    /// 5 秒一次，等滿 5 分鐘。
    static let maxBusyWaits = 60

    private let pace: ServerPace
    private var attempts = 1
    private var busyWaits = 0
    private var isClockFixed = false
    private var isSignedAgain = false
    private var isKeyRenewed = false
    private var isPurchaseChecked = false

    init(pace: ServerPace = .standard) {
        self.pace = pace
    }

    /// 沒收到回覆：斷線、逾時。伺服器可能做完了，同一個編號再送不會多扣。
    mutating func afterLost() -> Step {
        guard attempts < Self.maxAttempts else {
            return .stop
        }
        let seconds = pace.retryBaseSeconds * pow(2, Double(attempts - 1))
        attempts += 1
        return .wait(seconds: seconds)
    }

    /// `mayBePaid`：這次帶了訂閱的交易，或 Apple 還沒回答有沒有買。認不得的代碼一律不再送。
    mutating func after(_ refused: RefusedReply, mayBePaid: Bool) -> Step {
        switch refused.code {
        case "ai_down", "ai_busy", "unavailable":
            afterLost()
        case "busy":
            waitForPrevious()
        case "clock":
            fixClock(refused.serverSeconds)
        case "not_registered":
            renewKey()
        case "attest_failed":
            signAgain()
        case "needs_purchase":
            checkPurchase(mayBePaid)
        case "quota":
            // 可能買了卻照免費的字數算：伺服器沒拿到或不認那筆交易，跟 `needs_purchase` 同一回事。
            checkPurchase(mayBePaid && refused.unit == "chars")
        default:
            .stop
        }
    }

    private mutating func waitForPrevious() -> Step {
        guard busyWaits < Self.maxBusyWaits else {
            return .stop
        }
        busyWaits += 1
        return .wait(seconds: pace.busySeconds)
    }

    private mutating func fixClock(_ serverSeconds: Double?) -> Step {
        guard let serverSeconds, !isClockFixed else {
            return .stop
        }
        isClockFixed = true
        return .fixClock(serverSeconds: serverSeconds)
    }

    /// 多半是計數器晚到，同一把重簽就好；還是不行才換金鑰。
    private mutating func signAgain() -> Step {
        guard isSignedAgain else {
            isSignedAgain = true
            return .resend
        }
        return renewKey()
    }

    private mutating func renewKey() -> Step {
        guard !isKeyRenewed else {
            return .stop
        }
        isKeyRenewed = true
        return .newKey
    }

    private mutating func checkPurchase(_ isWorthAsking: Bool) -> Step {
        guard isWorthAsking, !isPurchaseChecked else {
            return .stop
        }
        isPurchaseChecked = true
        return .checkPurchase
    }
}
