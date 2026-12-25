import Foundation

/// 芋音伺服器說不行時回的東西。`message` 是伺服器寫好、可以直接給人看的一句，裡面沒有使用者的字。
/// 代碼照 `app-servers` 的「手機要接的」；認不得的留原字串，照 `message` 講，不自動重送。
struct ServerRefusal: Error, Equatable {
    enum Code: String {
        case needsPurchase = "needs_purchase"
        case quota
        case priceChanged = "price_changed"
        case tooMany = "too_many"
        case budget
        case refused
    }

    let statusCode: Int
    let error: String
    let message: String
    /// `quota`：這次要多少、還剩多少（點數或免費字數，看 `unit`）。
    var need: Int?
    var left: Int?
    var unit: String?
    /// `quota`：下次什麼時候又有得用。
    var nextAt: Date?
    /// `price_changed`：伺服器算出來要扣的點數。
    var cost: Int?

    var code: Code? {
        Code(rawValue: error)
    }

    /// 錄音中先整理碰到這幾種就停：每 15 秒再送一次只會把一天的次數用光，等按停止再說。
    var stopsLivePolishing: Bool {
        switch code {
        case .needsPurchase, .quota, .tooMany, .budget:
            true
        case .priceChanged, .refused, nil:
            false
        }
    }

    /// 點數或免費字數用完：錄音轉的字都在，留口語稿，不算出錯。
    var isOutOfAllowance: Bool {
        code == .quota || code == .needsPurchase
    }
}
