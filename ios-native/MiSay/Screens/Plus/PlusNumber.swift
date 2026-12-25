import Foundation

/// 付費頁與訂閱狀態頁的數字：千分位，小數最多一位（2.5 小時、9 小時）。
/// 固定用繁中的寫法：手機地區設成別國時，「10,000 字」不會變成「10.000 字」。
enum PlusNumber {
    private static let locale = Locale(identifier: "zh_Hant_TW")
    private static let maxDecimals = 1

    static func text(_ value: Int) -> String {
        value.formatted(.number.locale(locale))
    }

    /// 往下取：寧可少報，不多報。
    static func text(_ value: Double) -> String {
        let style = FloatingPointFormatStyle<Double>(locale: locale)
            .precision(.fractionLength(0 ... maxDecimals))
            .rounded(rule: .down)
        return value.formatted(style)
    }
}

extension PlusPeriod {
    /// 「每月」「每年」，照 App Store 讀來的週期，不看方案名稱猜。
    var everyWord: String {
        guard value == 1 else {
            return "每 \(text)"
        }
        switch unit {
        case .day: return "每天"
        case .month: return "每月"
        case .year: return "每年"
        }
    }
}
