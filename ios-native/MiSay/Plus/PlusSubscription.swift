import Foundation

/// 現在有效的那筆訂閱，從 Apple 驗證過的交易來的。`jws` 只給伺服器，不准進 log。
struct PlusSubscription: Equatable {
    /// 會不會續訂。只在 Apple 有回答時才有值。
    struct Renewal: Equatable {
        let willAutoRenew: Bool
        /// 下一期是哪個方案；換過方案會跟現在的不同。
        var nextPlan: PlusPlan?
        /// 扣款失敗、還在寬限期才有。
        var graceUntil: Date?
        /// 下次扣多少、哪個幣別。Apple 沒說就是 nil。
        var price: Decimal?
        var currencyCode: String?
    }

    enum Phase: Equatable {
        case trial
        case trialCancelled
        case active
        case cancelled
        /// Apple 沒扣到款，這天以前還能用。
        case paymentFailed(until: Date)
    }

    let transactionID: UInt64
    let originalID: UInt64
    let plan: PlusPlan
    let expiresAt: Date
    let isTrial: Bool
    let jws: String
    var groupID: String?
    var renewal: Renewal?

    /// 不知道會不會續訂時當成會：寧可多提醒一次要扣款，不能讓人以為不會扣。
    /// 寬限期排最前面：試用轉付費沒扣到款時，手上最新的還是試用那筆。
    var phase: Phase {
        if let graceUntil = renewal?.graceUntil {
            return .paymentFailed(until: graceUntil)
        }
        let isCancelled = renewal?.willAutoRenew == false
        if isTrial {
            return isCancelled ? .trialCancelled : .trial
        }
        return isCancelled ? .cancelled : .active
    }

    var isInTrial: Bool {
        phase == .trial || phase == .trialCancelled
    }

    /// 下次會扣的方案。
    var chargedPlan: PlusPlan {
        renewal?.nextPlan ?? plan
    }
}
