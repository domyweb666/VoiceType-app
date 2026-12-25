@testable import MiSay
import StoreKit
import UserNotifications
import XCTest

/// 訂閱狀態怎麼判斷，到期通知、首頁狀態條、設定兩列各寫什麼。
final class PlusSubscriptionTests: XCTestCase {
    private typealias Renewal = PlusSubscription.Renewal

    private let dates = PlusDates(timeZone: TimeZone(identifier: "Asia/Taipei") ?? .gmt)

    // MARK: - 狀態

    func test試用和付費_有沒有取消() throws {
        let cancelled = Renewal(willAutoRenew: false)
        XCTAssertEqual(try make(isTrial: true).phase, .trial, "不知道會不會續訂，當成會")
        XCTAssertEqual(try make(isTrial: true, renewal: cancelled).phase, .trialCancelled)
        XCTAssertEqual(try make().phase, .active)
        XCTAssertEqual(try make(renewal: cancelled).phase, .cancelled)
    }

    func test寬限期排最前面_試用轉付費沒扣到款也算() throws {
        let until = try day(2027, 1, 30)
        let renewal = Renewal(willAutoRenew: true, graceUntil: until)
        let subscription = try make(isTrial: true, renewal: renewal)
        XCTAssertEqual(subscription.phase, .paymentFailed(until: until))
        XCTAssertFalse(subscription.isInTrial)
    }

    func test付款丟出來的錯_自己取消和斷線分開() {
        typealias Outcome = PlusStore.PurchaseOutcome
        XCTAssertEqual(Outcome(StoreKitError.userCancelled), .cancelled)
        let offline = StoreKitError.networkError(URLError(.notConnectedToInternet))
        XCTAssertEqual(Outcome(offline), .failed(isOffline: true))
        XCTAssertEqual(Outcome(URLError(.timedOut)), .failed(isOffline: true))
        XCTAssertEqual(Outcome(StoreKitError.unknown), .failed(isOffline: false))
    }

    // MARK: - 到期通知

    func test到期通知_時間和字() throws {
        let notice = try XCTUnwrap(reminder(for: make(isTrial: true), price: "NT$2,990"))
        XCTAssertEqual(notice.fireAt, try day(2026, 12, 24, hour: 10))
        XCTAssertEqual(
            notice.body,
            "12 月 27 日扣年繳 NT$2,990。不想續訂，12 月 25 日以前取消，就不扣款。"
                + "已經取消的話，不用理這則。"
        )
    }

    func test到期通知_換方案金額和記號都換_讀不到價格只寫方案() throws {
        let renewal = Renewal(willAutoRenew: true, nextPlan: .monthly)
        let changed = try XCTUnwrap(
            reminder(for: make(isTrial: true, renewal: renewal), price: "NT$390")
        )
        XCTAssertTrue(changed.body.hasPrefix("12 月 27 日扣月繳 NT$390。"))
        let unpriced = try XCTUnwrap(reminder(for: make(isTrial: true), price: nil))
        XCTAssertTrue(unpriced.body.hasPrefix("12 月 27 日扣年繳。"))
        XCTAssertNotEqual(changed.stamp, unpriced.stamp)
    }

    func test到期通知_沒在試用_取消了_時間過了都不排() throws {
        let cancelled = Renewal(willAutoRenew: false)
        XCTAssertNil(reminder(for: nil, price: nil))
        XCTAssertNil(try reminder(for: make(), price: nil))
        XCTAssertNil(try reminder(for: make(isTrial: true, renewal: cancelled), price: nil))
        let tooLate = try day(2026, 12, 24, hour: 10)
        XCTAssertNil(try reminder(for: make(isTrial: true), price: nil, now: tooLate))
    }

    func test到期通知排的那則_固定編號_照當地十點_點了開狀態頁() throws {
        let notice = try XCTUnwrap(reminder(for: make(isTrial: true), price: nil))
        let request = TrialReminder.request(for: notice, dates: dates)
        XCTAssertEqual(request.identifier, TrialReminder.identifier)
        XCTAssertEqual(request.content.title, "芋音試用快到期了")
        XCTAssertEqual(request.content.userInfo[TrialReminder.opensPlusKey] as? Bool, true)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertNil(trigger.dateComponents.timeZone, "帶了時區，出國的人會在半夜收到")
        XCTAssertEqual(trigger.dateComponents.day, 24)
        XCTAssertEqual(trigger.dateComponents.hour, 10)
    }

    // MARK: - 首頁狀態條

    func test首頁_試用到期前三天才講() throws {
        let trial = try make(isTrial: true)
        XCTAssertNil(try home(trial, now: day(2026, 12, 23, hour: 23)))
        let notice = try XCTUnwrap(home(trial, price: "NT$2,990", now: day(2026, 12, 24)))
        XCTAssertEqual(
            notice.message,
            "試用到 12 月 27 日，那天扣 NT$2,990。不續的話，25 日以前取消。"
        )
        XCTAssertEqual(notice.actionTitle, "管理")
    }

    func test首頁_已經取消的兩種_不寫扣款() throws {
        let cancelled = Renewal(willAutoRenew: false)
        let now = try day(2026, 12, 25)
        XCTAssertEqual(
            try home(make(isTrial: true, renewal: cancelled), now: now)?.message,
            "已取消，可用到 12 月 27 日，不會扣款。"
        )
        XCTAssertEqual(
            try home(make(renewal: cancelled), now: now)?.message,
            "已取消續訂，可以用到 2026 年 12 月 27 日。"
        )
    }

    func test首頁_沒扣到款馬上講_照常續訂和沒訂的都不講() throws {
        let renewal = try Renewal(willAutoRenew: true, graceUntil: day(2027, 1, 30))
        let failed = try XCTUnwrap(home(make(renewal: renewal), now: day(2027, 1, 20)))
        XCTAssertEqual(failed.message, "Apple 這次沒扣到款，1 月 30 日以前還能用。")
        XCTAssertEqual(failed.actionTitle, "改付款方式")
        XCTAssertNil(try home(make(), now: day(2026, 12, 26)))
        XCTAssertNil(try home(nil, now: day(2026, 12, 26)))
    }

    // MARK: - 設定兩列

    func test設定_免費版() throws {
        let summary = try PlusSettingsSummary(subscription: nil, status: freeStatus())
        XCTAssertEqual(summary.plan, "看方案")
        XCTAssertEqual(summary.allowanceTitle, "這個月還能整理")
        XCTAssertEqual(summary.allowance, "2,400 字")
    }

    func test設定_試用中和已訂閱() throws {
        let trial = try summary(
            make(isTrial: true),
            points: ServerStatus.Points(left: 126, hours: 2.5, rewrites: 12)
        )
        XCTAssertEqual(trial.plan, "試用到 12 月 27 日")
        XCTAssertEqual(trial.allowanceTitle, "試用點數")
        XCTAssertEqual(trial.allowance, "126 點，約 2.5 小時")

        let paid = try summary(
            make(),
            points: ServerStatus.Points(left: 496, hours: 9, rewrites: 49)
        )
        XCTAssertEqual(paid.plan, "年繳")
        XCTAssertEqual(paid.allowanceTitle, "點數")
        XCTAssertEqual(paid.allowance, "496 點，約 9 小時")
    }

    func test設定_用完了寫哪天再給_不續訂的不寫到期後那次() throws {
        let empty = ServerStatus.Points(left: 0, hours: 0, rewrites: 0)
        XCTAssertEqual(try summary(make(), points: empty).allowance, "0 點，1 月 27 日再給")
        let cancelled = try make(renewal: Renewal(willAutoRenew: false))
        XCTAssertEqual(try summary(cancelled, points: empty).allowance, "0 點")
    }

    func test設定_沒網路_或買完伺服器還沒認到_不寫數字() throws {
        let offline = try PlusSettingsSummary(subscription: make(), status: nil, dates: dates)
        XCTAssertEqual(offline.plan, "年繳")
        XCTAssertEqual(offline.allowance, "連上網路後更新")
        let unknown = try PlusSettingsSummary(
            subscription: make(),
            status: freeStatus(),
            dates: dates
        )
        XCTAssertEqual(unknown.allowance, "連上網路後更新")
    }
}

private extension PlusSubscriptionTests {
    /// 到期日 2026 年 12 月 27 日下午三點。
    func make(
        isTrial: Bool = false,
        renewal: PlusSubscription.Renewal? = nil
    ) throws -> PlusSubscription {
        try PlusSubscription(
            transactionID: 1,
            originalID: 1,
            plan: .yearly,
            expiresAt: day(2026, 12, 27, hour: 15),
            isTrial: isTrial,
            jws: "",
            renewal: renewal
        )
    }

    func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) throws -> Date {
        let parts = DateComponents(year: year, month: month, day: day, hour: hour)
        return try XCTUnwrap(dates.calendar.date(from: parts))
    }

    func reminder(
        for subscription: PlusSubscription?,
        price: String?,
        now: Date = .distantPast
    ) -> TrialReminder.Notice? {
        TrialReminder.notice(for: subscription, price: price, now: now, dates: dates)
    }

    func home(
        _ subscription: PlusSubscription?,
        price: String? = nil,
        now: Date
    ) -> PlusHomeNotice? {
        PlusHomeNotice(subscription: subscription, price: price, now: now, dates: dates)
    }

    func freeStatus() throws -> ServerStatus {
        try JSONDecoder().decode(ServerStatus.self, from: Data(ServerStatusTests.free.utf8))
    }

    /// 下次給點排在 2027 年 1 月 27 日。
    func summary(
        _ subscription: PlusSubscription,
        points: ServerStatus.Points
    ) throws -> PlusSettingsSummary {
        let free = try freeStatus()
        let status = try ServerStatus(
            plan: .yearly,
            points: points,
            nextGrant: ServerStatus.Grant(
                at: day(2027, 1, 27).timeIntervalSince1970,
                points: 600
            ),
            subscription: nil,
            free: free.free,
            rules: free.rules
        )
        return PlusSettingsSummary(subscription: subscription, status: status, dates: dates)
    }
}
