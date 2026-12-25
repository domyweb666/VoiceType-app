import Foundation
import Observation

/// 伺服器回來說不行時記下的兩件事，畫面上的字跟著換。只留在記憶體，不記使用者的字。
@MainActor
@Observable
final class PlusCorrections {
    static let shared = PlusCorrections()

    /// 伺服器算出來跟手機不一樣的點數。不記的話，每次按都帶同一個舊數字，永遠做不成。
    private(set) var costs: [PlusCostKey: Int] = [:]
    /// 伺服器說要訂閱時手上的那筆交易；沒訂是 0。之後買了、換了一筆就不算數。
    private var refusedTransactionID: UInt64?

    func isRefused(_ subscription: PlusSubscription?) -> Bool {
        refusedTransactionID == Self.transactionID(of: subscription)
    }

    /// 收到失敗就叫。不自動再送，讓他看過新的數字自己按。
    func learn(from error: Error, feature: PlusRules.Feature, text: String) {
        guard case let .server(refusal)? = error as? OpenAIClient.Failure else {
            return
        }
        let store = PlusStore.shared
        switch refusal.code {
        case .priceChanged:
            if let cost = refusal.cost {
                let count = DictationStats.countCharacters(text)
                costs[PlusCostKey(feature: feature, characters: count)] = cost
            }
        case .needsPurchase:
            refusedTransactionID = Self.transactionID(of: store.subscription)
        case .quota:
            break
        case .tooMany, .budget, .refused, nil:
            return
        }
        Task { await store.refreshStatus() }
    }

    private static func transactionID(of subscription: PlusSubscription?) -> UInt64 {
        subscription?.transactionID ?? 0
    }
}

@MainActor
extension PlusQuote {
    /// 在畫面的 body 裡讀，點數、訂閱變了會跟著重畫。
    static var current: PlusQuote {
        let store = PlusStore.shared
        let corrections = PlusCorrections.shared
        return PlusQuote(
            route: store.route,
            status: store.isStatusCurrent ? store.status : nil,
            hasSubscription: store.subscription != nil,
            isRefused: corrections.isRefused(store.subscription),
            costs: corrections.costs
        )
    }
}
