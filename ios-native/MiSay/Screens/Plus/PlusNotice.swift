import Foundation

/// 買、恢復之後要講的那一句。自己按取消的不講話；恢復不到的另外跳框（`PlusAccountDialogs`）。
enum PlusNotice: Equatable {
    case purchaseOffline
    case purchaseFailed
    case waitingForFamily
    case restored
    case restoreOffline

    init?(purchase outcome: PlusStore.PurchaseOutcome) {
        switch outcome {
        case let .failed(isOffline):
            self = isOffline ? .purchaseOffline : .purchaseFailed
        case .pending:
            self = .waitingForFamily
        case .bought, .cancelled, .termsChanged:
            return nil
        }
    }

    init?(restore outcome: PlusStore.RestoreOutcome) {
        switch outcome {
        case .found:
            self = .restored
        case .offline:
            self = .restoreOffline
        case .nothing, .cancelled:
            return nil
        }
    }

    /// 買不成的兩句不寫「沒有扣款」：斷線的當下不知道 Apple 那邊收了沒，只講怎麼接回來。
    var message: String {
        switch self {
        case .purchaseOffline:
            "沒有買成，連不上 App Store。等一下再按一次。"
                + "收到 Apple 收據卻沒開通，按右上角「恢復購買」。"
        case .purchaseFailed:
            "沒有買成。等一下再按一次。收到 Apple 收據卻沒開通，按右上角「恢復購買」。"
        case .waitingForFamily:
            "已經送出，等家人同意。同意之後會自己開通。"
        case .restored:
            "找到了，芋音 Plus 已經接上。"
        case .restoreOffline:
            "連不上 App Store，還沒查到。等一下再按一次。"
        }
    }

    var glyph: StatusStrip.Glyph {
        switch self {
        case .purchaseOffline, .purchaseFailed, .restoreOffline: .failed
        case .waitingForFamily: .note
        case .restored: .done
        }
    }
}
