import Foundation

/// 使用者同不同意把文字送給 Claude（2026-12-20，Apple 審核指南 5.1.2(i)）。
/// 擋在 `ClaudeClient.send`；要改走 `AppSettings` 的三個方法。從舊版升上來的人也是「還沒問」。
enum AIConsent: String {
    case notAsked
    case granted
    case declined

    static let defaultsKey = "aiConsent"

    /// 沒存過、存的值認不得，都當還沒問：倒向不送。
    static func stored(in defaults: UserDefaults = .standard) -> AIConsent {
        let raw = defaults.string(forKey: defaultsKey) ?? ""
        return AIConsent(rawValue: raw) ?? .notAsked
    }
}
