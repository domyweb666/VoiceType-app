import Foundation

/// 每次送出前才填的那幾格：重送時要重填，跟內容分開。
struct ServerStamp {
    /// 秒。
    let seconds: Int
    let account: String
    let jws: String?
}

/// 一個請求的正文：功能自己的欄位，加上每條都要的那幾格。沒有值的整個不送，送 null 伺服器會當成格式錯。
struct ServerPayload<Content: Encodable>: Encodable {
    private enum StampKey: String, CodingKey {
        case seconds = "ts"
        case account
        case jws
        case requestID = "request_id"
        case points
    }

    let content: Content
    let stamp: ServerStamp
    let requestID: UUID?
    /// 畫面上寫的點數。不算在內容裡：伺服器說點數變了再按一次，還是同一件事。
    let points: Int?

    func encode(to encoder: Encoder) throws {
        try content.encode(to: encoder)
        var container = encoder.container(keyedBy: StampKey.self)
        try container.encode(stamp.seconds, forKey: .seconds)
        try container.encode(stamp.account, forKey: .account)
        try container.encodeIfPresent(stamp.jws, forKey: .jws)
        try container.encodeIfPresent(requestID, forKey: .requestID)
        try container.encodeIfPresent(points, forKey: .points)
    }
}

/// 詞彙照伺服器的上限先挑：新加的接在最後，所以留後面的。沒有詞就整個不送。
enum ServerVocabulary {
    static let maxWords = 300

    static func cleaned(_ vocabulary: [String]) -> [String]? {
        let words = vocabulary
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .suffix(maxWords)
        return words.isEmpty ? nil : Array(words)
    }
}

/// `/v1/status` 沒有自己的欄位。
struct StatusContent: Encodable {}

struct TidyContent: Encodable {
    let style: String
    let text: String
    let batchID: UUID
    let vocabulary: [String]?

    enum CodingKeys: String, CodingKey {
        case style, text, vocabulary
        case batchID = "batch_id"
    }
}

struct TitleContent: Encodable {
    let text: String
    let vocabulary: [String]?
}

struct RewriteContent: Encodable {
    let kind: String
    let text: String
    let instruction: String?
    let vocabulary: [String]?
}

struct ReviewContent: Encodable {
    let kind: String
    let text: String
    let vocabulary: [String]?
}

struct SplitContent: Encodable {
    let units: [String]
    let vocabulary: [String]?
}

struct PassageContent: Encodable {
    let kind: String
    let text: String
    let before: String?
    let after: String?
    let instruction: String?
    let vocabulary: [String]?
}
