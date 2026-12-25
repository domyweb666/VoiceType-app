import Foundation

/// 付費頁、狀態條、通知上的日期。照日曆日算，不用秒數加減：跨日光節約、月底、閏年才不會差一天。
/// 固定西曆：手機設成民國曆的人，也要跟 Apple 收據上的年份一樣。
struct PlusDates: Equatable {
    /// 到期前幾天提醒。通知和首頁狀態條同一天開始。
    static let reminderLeadDays = 3
    /// 最晚哪天取消：往前兩個日曆天，保證超過 Apple 要的 24 小時。
    static let cancelLeadDays = 2
    static let reminderHour = 10

    let calendar: Calendar

    init(timeZone: TimeZone = .current) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        calendar = gregorian
    }

    func end(of period: PlusPeriod, from start: Date) -> Date {
        adding(period.component, period.value, to: start)
    }

    func lastCancelDay(before end: Date) -> Date {
        adding(.day, -Self.cancelLeadDays, to: end)
    }

    func reminderDay(before end: Date) -> Date {
        adding(.day, -Self.reminderLeadDays, to: end)
    }

    /// 到期前三天的上午 10 點，照手機的時區。
    func reminderTime(before end: Date) -> Date? {
        calendar.date(
            bySettingHour: Self.reminderHour,
            minute: 0,
            second: 0,
            of: reminderDay(before: end)
        )
    }

    /// 到期前三天的那一天零點起，到期為止。
    func isInReminderWindow(now: Date, end: Date) -> Bool {
        now >= calendar.startOfDay(for: reminderDay(before: end)) && now < end
    }

    /// 「12 月 27 日」。
    func monthDay(_ date: Date) -> String {
        "\(calendar.component(.month, from: date)) 月 \(dayOfMonth(date))"
    }

    /// 「2027 年 12 月 27 日」。
    func fullDay(_ date: Date) -> String {
        "\(calendar.component(.year, from: date)) 年 \(monthDay(date))"
    }

    /// 年繳隔一年，要寫年份才知道是哪一次；月繳不用。
    func day(_ date: Date, for plan: PlusPlan) -> String {
        plan == .yearly ? fullDay(date) : monthDay(date)
    }

    /// 「25 日」。
    func dayOfMonth(_ date: Date) -> String {
        "\(calendar.component(.day, from: date)) 日"
    }

    /// 首頁狀態條的「25 日以前取消」；跟到期日不同月就把月份寫出來。
    func shortCancelDay(before end: Date) -> String {
        let cancelDay = lastCancelDay(before: end)
        let isSameMonth = calendar.isDate(cancelDay, equalTo: end, toGranularity: .month)
        return isSameMonth ? dayOfMonth(cancelDay) : monthDay(cancelDay)
    }

    private func adding(_ component: Calendar.Component, _ value: Int, to date: Date) -> Date {
        calendar.date(byAdding: component, value: value, to: date) ?? date
    }
}
