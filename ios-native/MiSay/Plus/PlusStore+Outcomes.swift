import Foundation
import StoreKit

/// 買、恢復的結局，付費頁照這個決定講哪一句。
extension PlusStore {
    enum PurchaseOutcome: Equatable {
        case bought
        case cancelled
        /// 等家人同意，之後從 `Transaction.updates` 進來。
        case pending
        /// 畫面上寫能試用，按下去才發現不能了：先不買，讓他看過新的金額和日期再按。
        case termsChanged
        case failed(isOffline: Bool)

        /// 付款丟出來的錯。
        init(_ error: Error) {
            switch error {
            case StoreKitError.userCancelled:
                self = .cancelled
            case StoreKitError.networkError:
                self = .failed(isOffline: true)
            default:
                self = .failed(isOffline: error is URLError)
            }
        }
    }

    enum RestoreOutcome {
        case found
        case nothing
        case offline
        case cancelled
    }
}
