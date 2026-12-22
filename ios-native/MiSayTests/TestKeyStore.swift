@testable import MiSay

/// 測試用：Claude 和 OpenAI 兩把金鑰一起存、一起刪。
/// 潤飾走 Claude、舊的轉錄測試走 OpenAI，兩邊都要有假金鑰，測完也都要清掉。
/// 2026-12-20 起送文字還要同意：存金鑰時順便設成同意，清掉時回到「還沒問」。要測沒同意的看 `AIConsentTests`。
struct TestKeyStore {
    private let stores = [APIKeyStore(.claude), APIKeyStore(.openAI)]

    /// 兩把都存成同一把假金鑰。
    func save(_ key: String) throws {
        for store in stores {
            try store.save(key)
        }
        AppSettings.shared.grantAIConsent()
    }

    /// 兩把都刪掉。
    func delete() throws {
        for store in stores {
            try store.delete()
        }
        AppSettings.shared.resetAIConsent()
    }
}
