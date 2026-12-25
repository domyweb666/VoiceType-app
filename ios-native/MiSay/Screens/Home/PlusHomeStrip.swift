import SwiftUI

/// 首頁頂上的訂閱狀態條，站在沒金鑰那張卡的位置。沒有話要講時整條不出現。
struct PlusHomeStrip: View {
    let onManage: () -> Void

    var body: some View {
        let store = PlusStore.shared
        let notice = PlusHomeNotice(
            subscription: store.subscription,
            price: store.renewalPriceText
        )
        if let notice {
            StatusStrip(
                glyph: notice.isProblem ? .failed : .note,
                message: notice.message,
                actionTitle: notice.actionTitle,
                action: onManage
            )
        }
    }
}
