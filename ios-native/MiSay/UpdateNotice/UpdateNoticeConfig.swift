import Foundation

/// 更新提示模組對外唯一的設定。整個 `UpdateNotice/` 資料夾不引用 App 其他型別，
/// 搬到別的 App：複製資料夾，換掉 `WhatsNewContent.swift` 的字，再寫一份自己的設定與樣式
/// （芋音的在 `App/UpdateNoticeSetup.swift`）。
struct UpdateNoticeConfig {
    /// 提示裡叫得出名字的那個，例如「芋音」。
    let appName: String
    let bundleID: String
    /// App Store 的國家代碼，查詢與商店網址都用它。
    let country: String
    /// 存檔 key 的前綴，同一台手機、同一個 App 裡不跟別的設定撞名。
    let keyPrefix: String
    let currentVersion: String

    /// 執行中的 App 是哪一版。CI 會蓋過專案檔裡的版本號，所以讀執行時的。
    static var runningVersion: String {
        let key = "CFBundleShortVersionString"
        return Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }
}
