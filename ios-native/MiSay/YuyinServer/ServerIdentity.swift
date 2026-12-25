import Foundation
import Security

/// 芋音伺服器認人用的，都在 Keychain：`account` 與 App Attest 的 keyId。內容不進錯誤、不進紀錄。
/// `account` 重裝還在，「清除所有資料」也不刪：每月的免費額度記在它上面，刪了等於再拿一份。
struct ServerIdentity {
    enum Failure: Error, Equatable {
        case keychain(OSStatus)
    }

    /// rawValue 是 Keychain 裡那一筆的身分，改了等於舊的找不到。
    private enum Item: String {
        case account
        case attestKey = "attest-key"
        case unregisteredKey = "attest-key-unregistered"
    }

    static let defaultService = "org.domyweb.misay.server"

    private let service: String

    /// 測試傳自己的名字，不碰到真的那幾筆。
    init(service: String = ServerIdentity.defaultService) {
        self.service = service
    }

    /// 沒有就產生一個。讀不到（不是沒有）就拋：這時產生新的，會把原本的額度弄丟。
    func account() throws -> String {
        if let stored = try read(.account) {
            return stored
        }
        let fresh = UUID().uuidString
        try add(fresh, as: .account)
        return fresh
    }

    /// 伺服器註冊過的那把。
    func attestKeyID() throws -> String? {
        try read(.attestKey)
    }

    func saveAttestKeyID(_ keyID: String) throws {
        try delete(.attestKey)
        try add(keyID, as: .attestKey)
    }

    /// 只丟剛剛用的那把：排在前面的請求可能已經換好新的了。
    func forgetAttestKeyID(_ used: String) throws {
        if try read(.attestKey) == used {
            try delete(.attestKey)
        }
    }

    /// 產生了、伺服器還沒收下的那把：不能拿來簽，只能拿來註冊。
    func unregisteredKeyID() throws -> String? {
        try read(.unregisteredKey)
    }

    func saveUnregisteredKeyID(_ keyID: String) throws {
        try delete(.unregisteredKey)
        try add(keyID, as: .unregisteredKey)
    }

    func forgetUnregisteredKeyID() throws {
        try delete(.unregisteredKey)
    }

    private func query(_ item: Item) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: item.rawValue,
        ]
    }

    private func read(_ item: Item) throws -> String? {
        var lookup = query(item)
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw Failure.keychain(status)
        }
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw Failure.keychain(errSecDecode)
        }
        return value
    }

    /// 等級跟金鑰那把一樣：錄音中鎖屏也讀得到，不會搬到別支手機。
    private func add(_ value: String, as item: Item) throws {
        var attributes = query(item)
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = APIKeyStore.accessibility
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw Failure.keychain(status)
        }
    }

    private func delete(_ item: Item) throws {
        let status = SecItemDelete(query(item) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw Failure.keychain(status)
        }
    }
}
