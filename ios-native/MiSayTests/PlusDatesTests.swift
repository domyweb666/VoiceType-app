@testable import MiSay
import XCTest

/// 扣款日、最晚取消日、提醒日照日曆算：跨月、跨年、閏年、換時區都不能差一天。金額不經過浮點數。
final class PlusDatesTests: XCTestCase {
    private let taipei = TimeZone(identifier: "Asia/Taipei") ?? .gmt
    private var dates: PlusDates {
        PlusDates(timeZone: taipei)
    }

    // MARK: - 日期

    func test到期前兩天取消_前三天提醒() throws {
        let end = try day(2026, 12, 27, hour: 15)
        XCTAssertEqual(dates.monthDay(dates.lastCancelDay(before: end)), "12 月 25 日")
        XCTAssertEqual(dates.monthDay(dates.reminderDay(before: end)), "12 月 24 日")
        XCTAssertEqual(dates.reminderTime(before: end), try day(2026, 12, 24, hour: 10))
        XCTAssertEqual(dates.shortCancelDay(before: end), "25 日")
    }

    func test跨月跨年_取消日把月份寫出來() throws {
        let newYear = try day(2027, 1, 1)
        XCTAssertEqual(dates.shortCancelDay(before: newYear), "12 月 30 日")
        XCTAssertEqual(dates.fullDay(dates.reminderDay(before: newYear)), "2026 年 12 月 29 日")
    }

    func test閏年二月() throws {
        let leap = try day(2028, 3, 1)
        XCTAssertEqual(dates.monthDay(dates.lastCancelDay(before: leap)), "2 月 28 日")
        XCTAssertEqual(dates.monthDay(dates.reminderDay(before: leap)), "2 月 27 日")
        let common = try day(2027, 3, 1)
        XCTAssertEqual(dates.monthDay(dates.lastCancelDay(before: common)), "2 月 27 日")
    }

    func test一期的結束_月底和閏日不會跑到下個月() throws {
        let month = PlusPeriod(value: 1, unit: .month)
        let year = PlusPeriod(value: 1, unit: .year)
        let week = PlusPeriod(value: 7, unit: .day)
        let monthEnd = try day(2027, 1, 31)
        let leapDay = try day(2028, 2, 29)
        let lastWeek = try day(2026, 12, 28)
        XCTAssertEqual(dates.monthDay(dates.end(of: month, from: monthEnd)), "2 月 28 日")
        XCTAssertEqual(dates.fullDay(dates.end(of: year, from: leapDay)), "2029 年 2 月 28 日")
        XCTAssertEqual(dates.fullDay(dates.end(of: week, from: lastWeek)), "2027 年 1 月 4 日")
    }

    func test同一個時刻_在不同時區是不同天() throws {
        let end = try day(2026, 12, 27, hour: 2)
        let london = try PlusDates(timeZone: XCTUnwrap(TimeZone(identifier: "Europe/London")))
        XCTAssertEqual(dates.monthDay(end), "12 月 27 日")
        XCTAssertEqual(london.monthDay(end), "12 月 26 日")
    }

    func test跨日光節約_提醒還是當地上午十點() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let newYork = PlusDates(timeZone: zone)
        // 2027 年 3 月 14 日凌晨撥快一小時。
        let end = try day(2027, 3, 16, hour: 9, in: zone)
        let reminder = try XCTUnwrap(newYork.reminderTime(before: end))
        XCTAssertEqual(reminder, try day(2027, 3, 13, hour: 10, in: zone))
    }

    func test提醒期間_從前三天零點到到期那一刻() throws {
        let end = try day(2026, 12, 27, hour: 15)
        let start = try day(2026, 12, 24)
        XCTAssertFalse(dates.isInReminderWindow(now: start.addingTimeInterval(-1), end: end))
        XCTAssertTrue(dates.isInReminderWindow(now: start, end: end))
        XCTAssertTrue(dates.isInReminderWindow(now: end.addingTimeInterval(-1), end: end))
        XCTAssertFalse(dates.isInReminderWindow(now: end, end: end))
    }

    func test年繳寫年份_月繳不寫() throws {
        let end = try day(2027, 12, 27)
        XCTAssertEqual(dates.day(end, for: .yearly), "2027 年 12 月 27 日")
        XCTAssertEqual(dates.day(end, for: .monthly), "12 月 27 日")
    }

    // MARK: - 金額

    func test省幾趴_無條件捨去_不到一趴不寫() {
        XCTAssertEqual(PlusPricing.savingPercent(monthly: 390, yearly: 2990), 36)
        XCTAssertNil(PlusPricing.savingPercent(monthly: 100, yearly: 1195))
        XCTAssertEqual(PlusPricing.savingPercent(monthly: 100, yearly: 1188), 1)
        XCTAssertNil(PlusPricing.savingPercent(monthly: 100, yearly: 1200))
        XCTAssertNil(PlusPricing.savingPercent(monthly: 100, yearly: 1300))
        XCTAssertNil(PlusPricing.savingPercent(monthly: 0, yearly: 0))
    }

    func test每月金額_大又沒小數才不寫小數() {
        XCTAssertTrue(PlusPricing.hidesFraction(yearly: 2990))
        XCTAssertFalse(PlusPricing.hidesFraction(yearly: 60), "一個月 5 元，小數不能省")
        XCTAssertFalse(PlusPricing.hidesFraction(yearly: Decimal(299_999) / 100))
        XCTAssertEqual(PlusPricing.perMonth(yearly: 1200), 100)
    }

    // MARK: - 工具

    private func day(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 0,
        in zone: TimeZone? = nil
    ) throws -> Date {
        let parts = DateComponents(year: year, month: month, day: day, hour: hour)
        return try XCTUnwrap(PlusDates(timeZone: zone ?? taipei).calendar.date(from: parts))
    }
}
