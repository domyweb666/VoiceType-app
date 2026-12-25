import Foundation

/// 首頁頂上那條跟訂閱有關的話。照常續訂、離到期還久的人沒有。
struct PlusHomeNotice: Equatable {
    let message: String
    let actionTitle: String
    let isProblem: Bool

    /// 扣款和「已經取消」都從到期前三天那天零點起才出現；沒扣到款馬上講。
    init?(
        subscription: PlusSubscription?,
        price: String?,
        now: Date = Date(),
        dates: PlusDates = PlusDates()
    ) {
        guard let subscription else {
            return nil
        }
        if case let .paymentFailed(until) = subscription.phase {
            message = "Apple 這次沒扣到款，\(dates.monthDay(until))以前還能用。"
            actionTitle = "改付款方式"
            isProblem = true
            return
        }
        let end = subscription.expiresAt
        guard dates.isInReminderWindow(now: now, end: end) else {
            return nil
        }
        switch subscription.phase {
        case .trial:
            let charge = price.map { " \($0)" } ?? subscription.chargedPlan.title
            message = "試用到 \(dates.monthDay(end))，那天扣\(charge)。"
                + "不續的話，\(dates.shortCancelDay(before: end))以前取消。"
        case .trialCancelled:
            message = "已取消，可用到 \(dates.monthDay(end))，不會扣款。"
        case .cancelled:
            message = "已取消續訂，可以用到 \(dates.day(end, for: subscription.plan))。"
        case .active, .paymentFailed:
            return nil
        }
        actionTitle = "管理"
        isProblem = false
    }
}
