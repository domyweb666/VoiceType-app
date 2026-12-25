import Foundation

/// 整理一塊要送的東西。先把這份存好再送：App 被關掉再開、或斷線重送，拿同一份才不會多扣。
/// 詞彙存的是當時的：伺服器連詞彙一起比，中間多加一個詞就會被當成另一次。
struct TidyRequest: Codable, Hashable {
    /// 同一輪整理的每一塊都一樣，點數才照整篇算。換整理方式或「再整理一次」要換新的。
    let batchID: UUID
    /// 這一塊的編號。`ServerRefusal.needsNewRequestID` 是 true 時換新的（`renewed`），其他照舊。
    let requestID: UUID
    let text: String
    /// `PolishStyle.rawValue`。
    let style: String
    let vocabulary: [String]?

    init(
        text: String,
        style: PolishStyle,
        vocabulary: [String],
        batchID: UUID = UUID(),
        requestID: UUID = UUID()
    ) {
        self.batchID = batchID
        self.requestID = requestID
        self.text = text
        self.style = style.rawValue
        self.vocabulary = ServerVocabulary.cleaned(vocabulary)
    }

    private init(_ old: TidyRequest, requestID: UUID) {
        batchID = old.batchID
        self.requestID = requestID
        text = old.text
        style = old.style
        vocabulary = old.vocabulary
    }

    /// 內容、那一輪都不變，只換編號。
    func renewed() -> TidyRequest {
        TidyRequest(self, requestID: UUID())
    }
}

/// 整理好的一塊。
struct TidyReply: Equatable {
    let text: String
    let charge: ServerCharge
}

/// 做完順便回的：扣了多少、還剩多少。伺服器讀不到剩多少時不寫，所以都可能沒有。
/// 重送成功的那次 `cost` 也會寫，不要自己累加，剩多少看 `left`。
struct ServerCharge: Decodable, Equatable {
    let plan: String?
    /// `points` 或 `chars`。
    let unit: String?
    let cost: Int?
    let left: Int?
}
