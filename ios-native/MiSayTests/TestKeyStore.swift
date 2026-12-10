@testable import MiSay

/// 測試用：Claude 和 OpenAI 兩把金鑰一起存、一起刪。
/// 潤飾走 Claude、舊的轉錄測試走 OpenAI，兩邊都要有假金鑰，測完也都要清掉。
struct TestKeyStore {
    private let stores = [APIKeyStore(.claude), APIKeyStore(.openAI)]

    /// 兩把都存成同一把假金鑰。
    func save(_ key: String) throws {
        for store in stores {
            try store.save(key)
        }
    }

    /// 兩把都刪掉。
    func delete() throws {
        for store in stores {
            try store.delete()
        }
    }
}
