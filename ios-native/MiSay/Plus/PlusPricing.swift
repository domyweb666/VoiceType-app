import Foundation

/// 年繳換算成每月、省幾 %。金額一律用 `Decimal`，不經過浮點數。
enum PlusPricing {
    private static let monthsPerYear: Decimal = 12
    private static let percentBase: Decimal = 100
    /// 每月金額到這麼大、原價又沒有小數，就不寫小數：NT$249，不寫 NT$249.17。
    private static let wholeAmountFloor: Decimal = 100

    static func perMonth(yearly: Decimal) -> Decimal {
        yearly / monthsPerYear
    }

    static func hidesFraction(yearly: Decimal) -> Bool {
        roundedDown(yearly) == yearly && perMonth(yearly: yearly) >= wholeAmountFloor
    }

    /// 無條件捨去；不到 1% 回 nil，畫面整句不出現。
    static func savingPercent(monthly: Decimal, yearly: Decimal) -> Int? {
        let fullPrice = monthly * monthsPerYear
        guard fullPrice > 0, yearly < fullPrice else {
            return nil
        }
        let percent = roundedDown((fullPrice - yearly) * percentBase / fullPrice)
        return percent >= 1 ? NSDecimalNumber(decimal: percent).intValue : nil
    }

    private static func roundedDown(_ amount: Decimal) -> Decimal {
        var source = amount
        var result = Decimal()
        NSDecimalRound(&result, &source, 0, .down)
        return result
    }
}
