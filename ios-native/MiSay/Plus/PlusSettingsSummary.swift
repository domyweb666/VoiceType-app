import Foundation

/// 設定頁「芋音 Plus」與點數兩列右邊的字。`status` 只給這次讀到的：沒讀到就請他連網路，不拿舊點數充數。
struct PlusSettingsSummary: Equatable {
    let plan: String
    let allowanceTitle: String
    let allowance: String

    init(subscription: PlusSubscription?, status: ServerStatus?, dates: PlusDates = PlusDates()) {
        guard let subscription else {
            plan = "看方案"
            allowanceTitle = "這個月還能整理"
            allowance = status.map { "\(PlusNumber.text($0.free.leftChars)) 字" }
                ?? PlusStatusText.offlineNote
            return
        }
        plan = subscription.isInTrial
            ? "試用到 \(dates.monthDay(subscription.expiresAt))"
            : subscription.plan.title
        allowanceTitle = subscription.isInTrial ? "試用點數" : "點數"
        allowance = Self.points(for: subscription, status: status, dates: dates)
    }

    /// 剛買完、伺服器還沒認到時沒有 `points`，跟沒讀到一樣講，不寫 0 點。
    private static func points(
        for subscription: PlusSubscription,
        status: ServerStatus?,
        dates: PlusDates
    ) -> String {
        guard let status, let points = status.points else {
            return PlusStatusText.offlineNote
        }
        let left = "\(PlusNumber.text(points.left)) 點"
        guard points.left == 0 else {
            return "\(left)，約 \(PlusNumber.text(points.hours)) 小時"
        }
        guard let grant = status.nextGrant else {
            return left
        }
        let grantDay = Date(timeIntervalSince1970: grant.at)
        // 不會再續訂的人，到期之後那次給點不會發生。
        let willRenew = subscription.phase == .active || subscription.phase == .trial
        guard willRenew || grantDay < subscription.expiresAt else {
            return left
        }
        return "\(left)，\(dates.monthDay(grantDay))再給"
    }
}
