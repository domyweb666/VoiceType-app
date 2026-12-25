import Foundation

/// AI 請求走哪條路（2026-12-25 米：「照計畫做完」）。
/// 正式版只走芋音伺服器。測試版先留著自己的金鑰那條，設定裡可以換，預設不變：
/// 伺服器還沒有懂後端的人審過，不能讓 TestFlight 的人一更新就走過去。上架前拿掉 `ownKey`。
enum AIRoute: String, CaseIterable {
    case ownKey
    case server

    static let defaultsKey = "aiRoute"

    static func stored(
        in defaults: UserDefaults = .standard,
        isTestBuild: Bool = TestBuild.isTestBuild
    ) -> AIRoute {
        guard isTestBuild else {
            return .server
        }
        return defaults.string(forKey: defaultsKey).flatMap(AIRoute.init(rawValue:)) ?? .ownKey
    }

    func store(in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.defaultsKey)
    }
}
