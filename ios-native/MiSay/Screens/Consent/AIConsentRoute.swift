import Foundation

/// 同意是照哪一條路問的。直接送給 Claude 時按的同意，不能拿來當成同意經過芋音伺服器：
/// 收字的人變了（審核指南 5.1.2(i)），換了路就回到「還沒問」，下次用 AI 前再問一次。
enum AIConsentRoute {
    static let defaultsKey = "aiConsentRoute"

    /// 沒記過的是這件事之前同意的，那時只有自己的金鑰這條路。
    static func remembered(in defaults: UserDefaults = .standard) -> AIRoute {
        defaults.string(forKey: defaultsKey).flatMap(AIRoute.init(rawValue:)) ?? .ownKey
    }

    static func remember(_ route: AIRoute, in defaults: UserDefaults = .standard) {
        defaults.set(route.rawValue, forKey: defaultsKey)
    }

    /// 按過「先不要」的不動：他沒有要送，換哪條路都一樣。
    static func dropOutdatedConsent(
        for route: AIRoute,
        settings: AppSettings = .shared,
        defaults: UserDefaults = .standard
    ) {
        if settings.aiConsent == .granted, remembered(in: defaults) != route {
            settings.resetAIConsent()
        }
    }
}
