import Foundation

/// 時間：解析官網的 ISO 8601、顯示「下午 2:18」「今天」「昨天」「12 月 14 日」。只做繁體中文，日期用西曆
enum SupportChatDates {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// 官網的時間可能是 …27.425Z，也可能帶到微秒 …27.425123+00:00。
    /// 小數秒的位數不固定，先拆出來，其餘交給 ISO8601DateFormatter，再把小數加回去
    static func parse(_ text: String) -> Date? {
        let parts = splitFraction(text)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        guard let whole = formatter.date(from: parts.whole) else {
            return nil
        }
        return whole.addingTimeInterval(parts.fraction)
    }

    /// 「…27.425123+00:00」拆成「…27+00:00」和 0.425123
    static func splitFraction(_ text: String) -> (whole: String, fraction: TimeInterval) {
        guard let time = text.firstIndex(of: "T"),
              let dot = text[time...].firstIndex(of: ".")
        else {
            return (text, 0)
        }
        let start = text.index(after: dot)
        let end = text[start...].firstIndex { !"0123456789".contains($0) } ?? text.endIndex
        let fraction = Double("0." + text[start ..< end]) ?? 0
        return (String(text[..<dot]) + text[end...], fraction)
    }

    /// 「上午 9:02」「下午 2:18」
    static func timeLabel(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let period = hour < 12 ? "上午" : "下午"
        let shown = hour % 12 == 0 ? 12 : hour % 12
        let paddedMinute = minute < 10 ? "0\(minute)" : "\(minute)"
        return "\(period) \(shown):\(paddedMinute)"
    }

    /// 清單上的短日期：「今天」「昨天」「12/9」；不是今年的「2025/12/9」
    static func shortDayLabel(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return "今天"
        }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)
        if let yesterday, calendar.isDate(date, inSameDayAs: yesterday) {
            return "昨天"
        }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let monthDay = "\(parts.month ?? 0)/\(parts.day ?? 0)"
        guard let year = parts.year, year != calendar.component(.year, from: now) else {
            return monthDay
        }
        return "\(year)/" + monthDay
    }

    /// 「今天」「昨天」「12 月 14 日」；不是今年的前面加年份
    static func dayLabel(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return "今天"
        }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)
        if let yesterday, calendar.isDate(date, inSameDayAs: yesterday) {
            return "昨天"
        }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let monthDay = "\(parts.month ?? 0) 月 \(parts.day ?? 0) 日"
        guard let year = parts.year, year != calendar.component(.year, from: now) else {
            return monthDay
        }
        return "\(year) 年 " + monthDay
    }
}
