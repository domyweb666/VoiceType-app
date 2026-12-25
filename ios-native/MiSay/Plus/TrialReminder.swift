import Foundation
import UserNotifications

/// 試用快到期的那一則通知，手機上排好、時間到由 iOS 發。固定一個 identifier：重排就是蓋掉，不會有兩則。
/// 使用者可能在 iPhone「設定」裡取消、之後沒再打開芋音，所以字裡留了「已經取消的話，不用理這則」。
struct TrialReminder {
    struct Notice: Equatable {
        let fireAt: Date
        let body: String
        /// 哪一筆、扣哪個方案。價格這次剛好讀不到時，用它看已經排好的那則還對不對。
        let stamp: String
    }

    static let identifier = "org.domyweb.misay.trial-ending"
    /// `NotificationRouter` 看到這個鍵就打開訂閱狀態頁。
    static let opensPlusKey = "opensPlus"
    static let title = "芋音試用快到期了"
    private static let stampKey = "trialStamp"

    /// 不用提醒就回 nil：沒在試用、已經取消、時間過了。
    static func notice(
        for subscription: PlusSubscription?,
        price: String?,
        now: Date = Date(),
        dates: PlusDates = PlusDates()
    ) -> Notice? {
        guard let subscription, subscription.phase == .trial,
              let fireAt = dates.reminderTime(before: subscription.expiresAt), fireAt > now
        else {
            return nil
        }
        let end = subscription.expiresAt
        let plan = subscription.chargedPlan
        let charge = plan.title + (price.map { " \($0)" } ?? "")
        let cancelDay = dates.monthDay(dates.lastCancelDay(before: end))
        return Notice(
            fireAt: fireAt,
            body: "\(dates.monthDay(end))扣\(charge)。不想續訂，\(cancelDay)以前取消，就不扣款。"
                + "已經取消的話，不用理這則。",
            stamp: "\(subscription.transactionID) \(plan.rawValue)"
        )
    }

    /// 要不要問權限：iOS 的權限框只會跳一次，允許過、按過不允許的都不再問。
    func isPermissionUndecided() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .notDetermined
    }

    /// 按不允許或出錯都不影響訂閱：首頁狀態條照樣會提醒。
    @MainActor
    func requestPermission(for store: PlusStore) async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound]
        )
        await reconcile(with: store)
    }

    /// 把排好的通知跟現在的訂閱對一次：換方案重排、取消續訂就刪、之後才打開權限的補排。
    /// 要等的先等完，最後一口氣看狀態、改通知，中間才不會被別次插進來。
    @MainActor
    func reconcile(with store: PlusStore) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests()
        // 走自己的金鑰時整個 App 沒有 Plus 的畫面，點了通知也沒有地方去。
        guard store.route == .server else {
            remove()
            return
        }
        guard store.hasAnswer else {
            return
        }
        guard let subscription = store.subscription, subscription.phase == .trial else {
            remove()
            return
        }
        let price = store.renewalPriceText
        guard settings.authorizationStatus == .authorized,
              let notice = Self.notice(for: subscription, price: price)
        else {
            return
        }
        let scheduled = pending.first { $0.identifier == Self.identifier }
        let stamp = scheduled?.content.userInfo[Self.stampKey] as? String
        if price == nil, stamp == notice.stamp {
            return
        }
        center.add(Self.request(for: notice), withCompletionHandler: nil)
    }

    /// 不帶時區：人飛到別的時區，照當地的上午 10 點發。
    static func request(
        for notice: Notice,
        dates: PlusDates = PlusDates()
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = notice.body
        content.sound = .default
        content.userInfo = [opensPlusKey: true, stampKey: notice.stamp]
        var fireAt = dates.calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: notice.fireAt
        )
        fireAt.calendar = Calendar(identifier: .gregorian)
        return UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: fireAt, repeats: false)
        )
    }

    private func remove() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }
}
