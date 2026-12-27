import Foundation

/// 訂閱狀態頁的文字。`status` 只給這次讀到的：沒讀到就寫「連上網路後更新」，不拿舊點數充數。
struct PlusStatusText {
    /// 最上面那張：哪天扣多少，或已經取消、沒扣到款。照常續訂的人沒有這張。
    struct Notice: Equatable {
        var caption: String?
        var headline: String?
        let detail: String
        var buttonTitle = PlusStatusText.manage
    }

    struct Points: Equatable {
        let caption: String
        let headline: String
        /// `headline` 裡的數字「360」，畫面要單獨放大。沒讀到點數就沒有。
        var number: String?
        var detail: String?
        var footnote: String?
        /// 進度條：這一期給的點數還剩幾成，0 到 1。沒讀到狀態就沒有。
        var fraction: Double?

        /// 讀屏把點數這塊當一句唸；畫面上數字拆開放大、下面那行在弧線底下，不能各唸各的。
        var spoken: String {
            [caption, headline, detail, footnote]
                .compactMap(\.self)
                .joined(separator: "，")
        }
    }

    static let manage = "管理訂閱"
    static let offlineNote = "連上網路後更新"

    let subscription: PlusSubscription
    let status: ServerStatus?
    /// App Store 現在的價格；沒讀到的方案不在裡面。
    let prices: [PlusPlan: String]
    var dates = PlusDates()

    var notice: Notice? {
        let end = subscription.expiresAt
        switch subscription.phase {
        case .trial:
            let cancelDay = dates.monthDay(dates.lastCancelDay(before: end))
            return Notice(
                caption: "試用中",
                headline: "\(dates.monthDay(end))扣\(chargeText)",
                detail: "不想續訂，\(cancelDay)以前按「管理訂閱」取消，就不會扣款。"
            )
        case .trialCancelled:
            return Notice(
                caption: "試用中",
                detail: "已取消，可用到 \(dates.monthDay(end))，不會扣款。"
            )
        case .active:
            return nil
        case .cancelled:
            return Notice(detail: "已取消續訂，可以用到 \(dates.day(end, for: subscription.plan))。")
        case let .paymentFailed(until):
            return Notice(
                detail: "Apple 這次沒扣到款，\(dates.monthDay(until))以前還能用。",
                buttonTitle: "改付款方式"
            )
        }
    }

    var points: Points {
        let caption = subscription.isTrial ? "試用的點數" : "點數"
        guard let status, let points = status.points else {
            return Points(caption: caption, headline: Self.offlineNote)
        }
        let left = PlusNumber.text(points.left)
        let hours = PlusNumber.text(points.hours)
        let rewrites = PlusNumber.text(points.rewrites)
        return Points(
            caption: caption,
            headline: "還有 \(left) 點",
            number: left,
            detail: "可以整理約 \(hours) 小時錄音，或改寫約 \(rewrites) 篇。",
            footnote: pointsFootnote(status),
            fraction: fraction(left: points.left, rules: status.rules)
        )
    }

    /// 不累積之後滿格固定：試用是試用送的點數，付費是每月給的點數。
    private func fraction(left: Int, rules: PlusRules) -> Double {
        let full = subscription.isTrial ? rules.trialPoints : rules.monthlyPoints
        guard full > 0 else {
            return 0
        }
        return min(1, max(0, Double(left) / Double(full)))
    }

    /// 「年繳 NT$2,990」。試用中寫到期會扣的那個方案，才跟上面那張的金額對得起來。
    var planText: String {
        named(subscription.isTrial ? subscription.chargedPlan : subscription.plan)
    }

    /// 只有會照常續訂的人有。排好要換方案的，把下次扣的那個方案和金額一起寫。
    var nextChargeText: String? {
        guard subscription.phase == .active else {
            return nil
        }
        let next = subscription.chargedPlan
        return next == subscription.plan ? endDay : "\(endDay)，\(named(next))"
    }

    /// 清單下面那句。已經取消、沒扣到款的人，上面那張講過了。
    var manageNote: String? {
        guard subscription.phase == .active else {
            return nil
        }
        let other = PlusPlan.allCases.first { $0 != subscription.chargedPlan }
        let change = other.map { "、要換成\($0.title)" } ?? ""
        return "要取消\(change)，都按「管理訂閱」。"
            + "取消之後，芋音 Plus 和點數還能用到 \(endDay)。"
    }

    private var endDay: String {
        dates.day(subscription.expiresAt, for: subscription.plan)
    }

    /// 讀不到價格時寫方案名稱，不寫金額，跟到期通知同一個寫法。
    private var chargeText: String {
        let plan = subscription.chargedPlan
        return prices[plan].map { " \($0)" } ?? plan.title
    }

    private func named(_ plan: PlusPlan) -> String {
        [plan.title, prices[plan]].compactMap(\.self).joined(separator: " ")
    }

    /// 不會再續訂的人，到期之後那次給點不會發生，不能寫。
    private func pointsFootnote(_ status: ServerStatus) -> String? {
        if subscription.isTrial {
            guard subscription.phase == .trial else {
                return nil
            }
            let monthly = PlusNumber.text(status.rules.monthlyPoints)
            return "開始付費那天換成每月 \(monthly) 點，試用剩的不帶過去。"
        }
        guard let grant = status.nextGrant else {
            return nil
        }
        let grantDay = Date(timeIntervalSince1970: grant.at)
        guard subscription.phase == .active || grantDay < subscription.expiresAt else {
            return nil
        }
        return "\(dates.monthDay(grantDay))再給 \(PlusNumber.text(grant.points)) 點，沒用完的不留。"
    }
}
