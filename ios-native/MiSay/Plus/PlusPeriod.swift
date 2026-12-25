import Foundation
import StoreKit

/// 一段期限（試用幾天、多久一期），從 App Store 讀來的。
struct PlusPeriod: Equatable {
    enum Unit {
        case day
        case month
        case year
    }

    private static let daysPerWeek = 7

    let value: Int
    let unit: Unit

    init(value: Int, unit: Unit) {
        self.value = value
        self.unit = unit
    }

    /// 認不得的單位回 nil：寧可當讀不到，不猜一個日期給人看。
    init?(_ period: Product.SubscriptionPeriod, count: Int = 1) {
        let total = period.value * count
        switch period.unit {
        case .day: self.init(value: total, unit: .day)
        case .week: self.init(value: total * Self.daysPerWeek, unit: .day)
        case .month: self.init(value: total, unit: .month)
        case .year: self.init(value: total, unit: .year)
        @unknown default: return nil
        }
    }

    /// 「7 天」。
    var text: String {
        switch unit {
        case .day: "\(value) 天"
        case .month: "\(value) 個月"
        case .year: "\(value) 年"
        }
    }

    /// 價格後面的「／月」「／年」。
    var priceSuffix: String {
        guard value == 1 else {
            return "／" + text
        }
        switch unit {
        case .day: return "／天"
        case .month: return "／月"
        case .year: return "／年"
        }
    }

    var component: Calendar.Component {
        switch unit {
        case .day: .day
        case .month: .month
        case .year: .year
        }
    }
}
