import Foundation

/// 方塊 M6：金鑰最近用起來怎樣（片 U3b，改版第 3 項）。設定第一層那列與金鑰頁頂上讀它。
/// 只記回的是哪一種結果、上次整理成功的時間，不記金鑰本身，所以放 UserDefaults，不進 Keychain。
/// 2026-12-10 起看的是 Claude 金鑰：寫的地方是金鑰頁「儲存並驗證」、潤飾那一步（`TranscriptionQueue.polishChunk`）；
/// 換新金鑰、刪金鑰時清掉。
struct APIKeyHealth {
    /// 設定那列右邊的四種寫法。存進 UserDefaults 的只有後三種；有沒有金鑰看 Keychain，不另外存。
    enum Status: String {
        case notSet
        case usable
        case unusable
        case quotaExhausted

        var title: String {
            switch self {
            case .notSet:
                "未設定"
            case .usable:
                "可以用"
            case .unusable:
                "不能用"
            case .quotaExhausted:
                "額度用完"
            }
        }

        /// 這兩種前面放紅色驚嘆號；字本身也講了，顏色不單獨承載意義。
        var needsAttention: Bool {
            self == .unusable || self == .quotaExhausted
        }
    }

    private enum Key {
        static let status = "apiKeyHealthStatus"
        static let lastSucceededAt = "apiKeyLastSucceededAt"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 上次轉錄成功的時間。驗證成功不算：驗證沒整理任何東西，寫「上次整理成功」會講錯話。
    var lastSucceededAt: Date? {
        defaults.object(forKey: Key.lastSucceededAt) as? Date
    }

    /// 有金鑰卻一筆紀錄都沒有（舊版升上來、存了還沒驗）時當「可以用」：
    /// 不在還沒出事時嚇人，真的不能用，下一次整理就會記下來。
    func status(hasKey: Bool) -> Status {
        guard hasKey else {
            return .notSet
        }
        let stored = defaults.string(forKey: Key.status).flatMap(Status.init(rawValue:))
        guard let stored, stored != .notSet else {
            return .usable
        }
        return stored
    }

    func recordVerified() {
        defaults.set(Status.usable.rawValue, forKey: Key.status)
    }

    func recordTranscribed(at date: Date = .now) {
        defaults.set(Status.usable.rawValue, forKey: Key.status)
        defaults.set(date, forKey: Key.lastSucceededAt)
    }

    /// 只有金鑰本身的問題才改狀態；沒網路、OpenAI 忙、請求被拒跟這把金鑰無關，留著上一次的結果。
    func record(_ failure: OpenAIClient.Failure) {
        switch failure {
        case .invalidAPIKey:
            defaults.set(Status.unusable.rawValue, forKey: Key.status)
        case .quotaExhausted:
            defaults.set(Status.quotaExhausted.rawValue, forKey: Key.status)
        case .missingAPIKey, .consentRequired, .invalidPath, .rateLimited, .serverError:
            break
        case .rejected, .malformedResponse, .timedOut, .transport, .server:
            break
        }
    }

    /// 轉錄成功時叫。只有 OpenAI 轉的才算：Apple 本機轉成功不代表這把金鑰能用，也沒花到它。
    func recordTranscribed(by engine: TranscriptionEngine, at date: Date = .now) {
        guard engine == .openAI else {
            return
        }
        recordTranscribed(at: date)
    }

    /// 記下這次失敗、原樣交回，讓呼叫的地方一行寫完。
    static func noted(_ failure: OpenAIClient.Failure) -> OpenAIClient.Failure {
        APIKeyHealth().record(failure)
        return failure
    }

    /// 換了一把新的、或刪掉了：舊金鑰的結果與時間不算這把的。
    func reset() {
        defaults.removeObject(forKey: Key.status)
        defaults.removeObject(forKey: Key.lastSucceededAt)
    }
}
