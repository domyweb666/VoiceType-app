import Foundation

/// 走芋音伺服器整理到一半的那一輪（2026-12-25）。送之前先存：App 被關掉再開，拿一模一樣的內容重送才不會多扣。
struct TidyRound: Codable, Hashable {
    /// 同一輪每一塊都一樣，點數照整篇算。換整理方式、「再整理一次」是新的一輪。
    var batchID = UUID()
    /// `PolishStyle.rawValue`。
    var style: String
    /// 做好的塊：送去的原文與整理好的，一一對應。只有空白的塊沒送，整理好的那格是空字串。
    var sources: [String] = []
    var drafts: [String] = []
    /// 送出去、還沒收到結果的那一塊。
    var sending: TidyRequest?
    /// 文字稿前段整理好、後段還是口語稿時，後段那幾塊的原文。
    var rest: [String] = []
    /// 這一輪已經算過錢的字數：接著做的點數只補差額。
    var chargedCharacters = 0
    /// 額度不夠、被伺服器拒絕而停下的時間。有值就不自動接著做，等使用者按。
    var stoppedAt: Date?
    /// 後面又接了別的字、或插在別的字中間的時間：`rest` 就不一定是文字稿的結尾了（`Transcript+Untidied`）。
    var followedAt: Date?
}

extension TidyRound {
    init(style: PolishStyle) {
        self.init(style: style.rawValue)
    }

    var polishStyle: PolishStyle {
        PolishStyle(rawValue: style) ?? .defaultStyle
    }

    /// 存著的那份就是這一塊就沿用，不然開一個新編號。
    mutating func prepare(_ piece: String, vocabulary: [String]) -> TidyRequest {
        if let sending, sending.text == piece, sending.batchID == batchID, sending.style == style {
            return sending
        }
        let request = TidyRequest(
            text: piece,
            style: polishStyle,
            vocabulary: vocabulary,
            batchID: batchID
        )
        sending = request
        return request
    }

    mutating func finish(_ piece: String, draft: String) {
        sources.append(piece)
        drafts.append(draft)
        sending = nil
        chargedCharacters += DictationStats.countCharacters(piece)
    }

    /// 編號不能再用的換掉，不然之後每次送都是同一個錯；被拒絕的記下來，不自動再送。
    /// 額度不夠的伺服器沒做也沒扣，編號不用留：下次先比點數再決定送多少。
    mutating func note(_ failure: OpenAIClient.Failure) {
        if case let .server(refusal) = failure {
            if refusal.isOutOfAllowance {
                sending = nil
            } else if refusal.needsNewRequestID {
                sending = sending?.renewed()
            }
        }
        if failure.stopsAutomaticTidy {
            stoppedAt = Date()
        }
    }

    /// 原文已經變了：留開頭還對得上的那幾塊，後面的重做。
    mutating func keepPrefix(matching text: String) {
        let isPaired = sources.count == drafts.count
        let kept = isPaired ? TidyPlan.keptCount(of: sources, in: text) : 0
        sources = Array(sources.prefix(kept))
        drafts = Array(drafts.prefix(kept))
    }
}

/// 存檔外面包的一層：這一欄解不開就當沒有，不能讓整篇被當成壞檔搬走。
struct SavedTidyRound: Codable, Hashable {
    let round: TidyRound?

    init(_ round: TidyRound) {
        self.round = round
    }

    init(from decoder: Decoder) {
        round = try? TidyRound(from: decoder)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let round {
            try container.encode(round)
        } else {
            try container.encodeNil()
        }
    }
}

extension OpenAIClient.Failure {
    /// 伺服器說不行、或回來的東西看不懂：再送還是一樣，有的還會再花錢。斷線、逾時、伺服器一時忙不算，
    /// 跟自己的金鑰那條一樣，回到前景時自動接著做。
    var stopsAutomaticTidy: Bool {
        switch self {
        case let .server(refusal):
            !refusal.isTemporary
        case .rejected, .malformedResponse:
            true
        default:
            false
        }
    }

    /// 錄音中先整理要不要停到這次錄完。其他的隔一陣子再送（`liveTidyPauseSeconds`）。
    var stopsLiveTidy: Bool {
        switch self {
        case let .server(refusal):
            refusal.stopsLivePolishing
        case .rejected, .malformedResponse:
            true
        default:
            false
        }
    }
}
