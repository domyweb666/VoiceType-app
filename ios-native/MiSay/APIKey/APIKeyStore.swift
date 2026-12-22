import Foundation
import Security

/// 方塊 M6：金鑰只准走這裡（安全標準一 🔴）。2026-12-10 起有兩把：潤飾用的 Claude（主要的），
/// 與舊的 OpenAI 轉錄（進階裡還選得到才用）。各存各的一筆，互不覆蓋。
/// 只做存、讀、刪。不驗證金鑰（片 B2）、不連網、沒有畫面（片 B3）。
/// 金鑰的內容不准出現在錯誤、log、測試輸出裡，所以 Failure 只帶系統狀態碼。
struct APIKeyStore {
    enum Failure: Error, Equatable {
        case emptyKey
        case saveFailed(OSStatus)
        case readFailed(OSStatus)
        case deleteFailed(OSStatus)
    }

    /// 哪一家的金鑰。rawValue 是 Keychain 裡那一筆的身分，不是秘密；秘密是值。改了等於舊金鑰找不到。
    enum Provider: String {
        case claude = "org.domyweb.misay.claude"
        case openAI = "org.domyweb.misay.openai"
    }

    private static let account = "api-key"

    let provider: Provider

    init(_ provider: Provider) {
        self.provider = provider
    }

    /// 存之前去掉前後空白：貼上時多帶一個換行是「金鑰明明對卻說錯」最常見的原因。
    func save(_ rawKey: String) throws {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw Failure.emptyKey
        }

        // 先刪舊的再加新的，比 SecItemUpdate 少一條分支；兩步都要成功才算存好。
        // 刪成功、加失敗時舊金鑰已不在，倒向「沒金鑰、要重貼」這一側，不會留半套。
        let deleteStatus = SecItemDelete(query as CFDictionary)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            throw Failure.saveFailed(deleteStatus)
        }

        var attributes = query
        attributes[kSecValueData as String] = Data(key.utf8)
        attributes[kSecAttrAccessible as String] = Self.accessibility
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw Failure.saveFailed(status)
        }
    }

    /// 沒存過回 nil（第一次打開本來就沒有，不算錯）；Keychain 出錯才拋。
    func read() throws -> String? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw Failure.readFailed(status)
        }
        guard let data = result as? Data, let key = String(data: data, encoding: .utf8) else {
            throw Failure.readFailed(errSecDecode)
        }
        return key
    }

    /// v0.2.1 以前存的那一筆是「解鎖時才讀得到」：App 一打開（這時一定解鎖著）就改成新的等級。
    /// 沒存過不算錯；改不了也不擋任何事，只是鎖屏時補轉會等到解鎖再做。
    func upgradeAccessibility() {
        let update = [kSecAttrAccessible as String: Self.accessibility]
        _ = SecItemUpdate(query as CFDictionary, update as CFDictionary)
    }

    /// 真的刪掉 Keychain 那一筆（安全標準一第四條）；本來就沒有也算成功。
    func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw Failure.deleteFailed(status)
        }
    }

    /// 只在這台裝置：不會搬到新手機，換手機要重貼（PRD 備份那條）。開機後第一次解鎖就讀得到（S2-6）：
    /// 錄音中鎖屏時 App 還醒著、同時在補轉舊錄音，原本的「解鎖時才讀得到」會讀失敗，被當成錄音壞了。
    static let accessibility = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: provider.rawValue,
            kSecAttrAccount as String: Self.account,
        ]
    }
}
