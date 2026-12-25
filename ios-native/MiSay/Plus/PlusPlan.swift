import Foundation

/// 芋音 Plus 的兩個方案，rawValue 是 App Store 商品編號的最後一段。
enum PlusPlan: String, CaseIterable, Identifiable {
    case monthly
    case yearly

    private static let productPrefix = "org.domyweb.misay.plus."

    init?(productID: String) {
        guard let plan = Self.allCases.first(where: { $0.productID == productID }) else {
            return nil
        }
        self = plan
    }

    var id: String {
        rawValue
    }

    var productID: String {
        Self.productPrefix + rawValue
    }

    var title: String {
        switch self {
        case .monthly: "月繳"
        case .yearly: "年繳"
        }
    }

    /// 「之後每月自動續訂」「每年續訂」。
    var renewalWord: String {
        switch self {
        case .monthly: "每月"
        case .yearly: "每年"
        }
    }
}
