import Foundation

/// 舊版留在 Keychain 的金鑰：Claude 的（2026-12-27 起一律走芋音伺服器）和 OpenAI 的（2026-12-10 起轉錄用 iPhone 內建）。
/// App 用不到了，只有使用者自己按才刪，不自動刪。
struct OldAPIKeys {
    private let stores = [APIKeyStore(.claude), APIKeyStore(.openAI)]
    /// 任一把還存著。
    private(set) var isStored = false
    private(set) var deleteFailed = false

    mutating func reload() {
        // 讀不到就不出現：沒把握的時候不說「有一把」。
        isStored = stores.contains { (try? $0.read()) != nil }
    }

    /// 兩把一起刪；一把刪不掉，另一把照刪。
    mutating func delete() {
        deleteFailed = false
        for store in stores {
            do {
                try store.delete()
            } catch {
                deleteFailed = true
            }
        }
        isStored = deleteFailed
    }
}
