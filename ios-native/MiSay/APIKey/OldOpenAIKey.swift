import Foundation

/// 舊版留在 Keychain 的 OpenAI 金鑰（2026-12-20）。轉錄改用 iPhone 內建之後用不到，以前又沒有地方刪。
/// 只有使用者自己按才刪，不自動刪。
struct OldOpenAIKey {
    private let store = APIKeyStore(.openAI)
    private(set) var isStored = false
    private(set) var deleteFailed = false

    mutating func reload() {
        // 讀不到就不出現：沒把握的時候不說「有一把」。
        isStored = (try? store.read()) != nil
    }

    mutating func delete() {
        do {
            try store.delete()
            isStored = false
            deleteFailed = false
        } catch {
            deleteFailed = true
        }
    }
}
