import CryptoKit
import Foundation

/// 自己按的功能（改寫、看整篇、拆篇、潤飾這段）還沒拿到結果的 `request_id`。
/// 伺服器可能做完了、手機沒收到：同樣的內容再按一次沿用同一個，才不會多扣。拿到結果就刪。
/// 存的是內容的 SHA256，不存字。整理的編號跟那一塊一起存在進度裡（`TidyRequest`），不在這裡。
struct OpenServerRequests {
    /// 伺服器認同一個編號 24 小時。
    static let lifetimeSeconds: TimeInterval = 24 * 60 * 60
    static let defaultsKey = "openServerRequests"

    /// 讀出來改完存回去要一次做完，兩個功能同時按才不會蓋掉彼此的。
    private static let lock = NSLock()

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 鍵要排序：同樣的內容每次編出來才一樣。
    static func fingerprint(path: String, content: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var hash = SHA256()
        hash.update(data: Data(path.utf8))
        try hash.update(data: encoder.encode(content))
        return Data(hash.finalize()).base64EncodedString()
    }

    /// 送之前就記下來：按了取消又馬上再按，也拿得到同一個。
    func requestID(for fingerprint: String, now: Date = .now) -> UUID {
        Self.lock.withLock {
            var requests = load(now: now)
            if let open = requests[fingerprint] {
                return open.requestID
            }
            let fresh = OpenServerRequest(requestID: UUID(), startedAt: now)
            requests[fingerprint] = fresh
            save(requests)
            return fresh.requestID
        }
    }

    /// 只刪這一個編號：同樣的內容可能已經換了新的在做。
    func remove(_ fingerprint: String, requestID: UUID, now: Date = .now) {
        Self.lock.withLock {
            var requests = load(now: now)
            guard requests[fingerprint]?.requestID == requestID else {
                return
            }
            requests[fingerprint] = nil
            save(requests)
        }
    }

    /// 過期的順手不要。時間比現在晚（手機時間往回調過）也當過期。
    private func load(now: Date) -> [String: OpenServerRequest] {
        guard let data = defaults.data(forKey: Self.defaultsKey) else {
            return [:]
        }
        let stored = try? JSONDecoder().decode([String: OpenServerRequest].self, from: data)
        return (stored ?? [:]).filter { _, request in
            let age = now.timeIntervalSince(request.startedAt)
            return age >= 0 && age < Self.lifetimeSeconds
        }
    }

    private func save(_ requests: [String: OpenServerRequest]) {
        do {
            try defaults.set(JSONEncoder().encode(requests), forKey: Self.defaultsKey)
        } catch {
            // 沒存到只是再按一次會換新編號，這次照做。
            DiagnosticLog.shared.record("還沒做完的編號沒存到")
        }
    }
}

private struct OpenServerRequest: Codable {
    let requestID: UUID
    let startedAt: Date
}
