import Foundation

/// 測試區只給 Debug 和 TestFlight 看。
enum TestBuild {
    private static let sandboxReceiptName = "sandboxReceipt"

    /// TestFlight 裝的 App 收據檔名是 `sandboxReceipt`，App Store 下載的是 `receipt`；認不出來就當正式版，不顯示。
    /// 不用 StoreKit 的 `AppTransaction`：那個要等、可能要連網，第一次還可能跳登入。
    static var isTestBuild: Bool {
        #if DEBUG
            return true
        #else
            return isSandbox(receiptURL: Bundle.main.appStoreReceiptURL)
        #endif
    }

    static func isSandbox(receiptURL: URL?) -> Bool {
        receiptURL?.lastPathComponent == sandboxReceiptName
    }
}
