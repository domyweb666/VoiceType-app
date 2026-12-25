import Foundation

/// 這位訂戶下次真的會扣的金額。漲價後留原價的人，跟付費頁上現在的價格不一樣。
extension PlusSubscription {
    /// Apple 沒說就是 nil：寧可不寫金額，不拿現在的定價猜。
    func renewalPriceText(offers: [PlusOffer]) -> String? {
        guard let price = renewal?.price, let code = renewal?.currencyCode else {
            return nil
        }
        // 幣別一樣就照 App Store 的寫法，跟付費頁上的金額長得一樣。
        let offer = offers.first { $0.plan == chargedPlan }
        if let offer, let format = offer.priceFormat, format.currencyCode == code {
            return price == offer.price ? offer.displayPrice : price.formatted(format)
        }
        let taiwan = Locale(identifier: "zh_Hant_TW")
        return price.formatted(Decimal.FormatStyle.Currency(code: code, locale: taiwan))
    }

    /// 訂閱狀態頁用的價格：會再扣款的那個方案換成這位訂戶的續訂價，讀不到就拿掉。
    func prices(offers: [PlusOffer]) -> [PlusPlan: String] {
        let listed = offers.map { ($0.plan, $0.displayPrice) }
        var prices = Dictionary(uniqueKeysWithValues: listed)
        if phase == .active || phase == .trial {
            prices[chargedPlan] = renewalPriceText(offers: offers)
        }
        return prices
    }
}
