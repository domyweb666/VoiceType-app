import Foundation

/// 芋音伺服器 `/v1/status` 回的東西：付費頁、設定頁、訂閱狀態頁、按之前的點數都從這裡讀。
/// 點數、時數、篇數都不寫死在手機：TestFlight 之後要調，寫死就得重新送審。
struct ServerStatus: Codable, Equatable {
    /// 存字串不存列舉的欄位都由伺服器決定；方案認不得就當解不開，不猜成付費。
    enum Plan: String, Codable {
        case free
        case trial
        case monthly
        case yearly
    }

    struct Points: Codable, Equatable {
        let left: Int
        let hours: Double
        let rewrites: Int
    }

    struct Grant: Codable, Equatable {
        /// 哪天再給，秒。名字跟伺服器的欄位一樣。
        // swiftlint:disable:next identifier_name
        let at: Double
        let points: Int
    }

    struct Subscription: Codable, Equatable {
        let productID: String
        let expiresAt: Double?
        let graceUntil: Double?
        /// 伺服器也不知道會不會續訂時是 nil，跟 false 不一樣，所以留可省略。
        // swiftlint:disable:next discouraged_optional_boolean
        let autoRenew: Bool?

        // swiftlint:disable:next nesting
        enum CodingKeys: String, CodingKey {
            case productID = "product_id"
            case expiresAt = "expires_at"
            case graceUntil = "grace_until"
            case autoRenew = "auto_renew"
        }
    }

    struct Free: Codable, Equatable {
        let leftChars: Int
        let weeklyChars: Int
        let resetsAt: Double

        // swiftlint:disable:next nesting
        enum CodingKeys: String, CodingKey {
            case leftChars = "left_chars"
            case weeklyChars = "weekly_chars"
            case resetsAt = "resets_at"
        }
    }

    let plan: Plan
    let points: Points?
    let nextGrant: Grant?
    let subscription: Subscription?
    let free: Free
    let rules: PlusRules

    enum CodingKeys: String, CodingKey {
        case plan, points, subscription, free, rules
        case nextGrant = "next_grant"
    }

    var isPlus: Bool {
        plan != .free
    }
}
