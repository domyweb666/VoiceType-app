import Foundation

/// 付費頁上的一個方案，全部從 App Store 讀來。`trial` 是 nil 就是今天付款今天扣。
struct PlusOffer: Equatable {
    let plan: PlusPlan
    let price: Decimal
    let displayPrice: String
    let period: PlusPeriod
    /// 年繳才有：「NT$249」。
    var perMonthText: String?
    var trial: PlusPeriod?
    /// App Store 寫這個價格的格式，續訂價照它寫。
    var priceFormat: Decimal.FormatStyle.Currency?
}

extension PlusStore {
    /// 這位訂戶下次會扣的金額；還沒讀到是 nil。
    var renewalPriceText: String? {
        subscription?.renewalPriceText(offers: offers)
    }
}
