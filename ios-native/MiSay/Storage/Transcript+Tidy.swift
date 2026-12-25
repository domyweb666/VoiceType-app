import Foundation

/// 走芋音伺服器整理到一半時，一篇裡存什麼、怎麼接（2026-12-25）。都是純判斷，送出去在 `TranscriptionQueue+Tidy`。
/// 兩種一半：還沒有文字稿的，做好的塊在 `polishedChunks`；額度用完的，文字稿是「整理好的＋後面口語稿」，
/// 還沒整理的原文記在 `tidyRound.rest`。
extension Transcript {
    var tidyRound: TidyRound? {
        get { savedTidyRound?.round }
        set { savedTidyRound = newValue.map { SavedTidyRound($0) } }
    }

    var repolishRound: TidyRound? {
        get { savedRepolishRound?.round }
        set { savedRepolishRound = newValue.map { SavedTidyRound($0) } }
    }

    mutating func clearTidyRounds() {
        savedTidyRound = nil
        savedRepolishRound = nil
    }

    // MARK: - 給畫面讀

    /// 前段整理好了，後面還有口語稿可以接著整理（`TranscriptionQueue.polishOnRequest`）。
    var isPartlyTidied: Bool {
        !untidiedRest.isEmpty
    }

    /// 這篇還有多少字沒整理，空白不算。整理完了、後面那段被手改過的是 0。
    var untidiedCharacters: Int {
        let texts = draftText == nil ? [rawText] : untidiedRest
        let all = texts.reduce(0) { $0 + DictationStats.countCharacters($1) }
        guard draftText == nil else {
            return all
        }
        let done = DictationStats.countCharacters(tidiedChunks.sources.joined())
        return max(0, all - done)
    }

    /// 文字稿裡還沒整理的那幾塊。逐字找得到、而且只有一處的才算：改過一個字就是人的字，不送也不換。
    var untidiedRest: [String] {
        guard let draftText, let rest = tidyRound?.rest else {
            return []
        }
        return rest.filter { !Self.isBlank($0) && Self.onlyRange(of: $0, in: draftText) != nil }
    }

    // MARK: - 還沒有文字稿

    /// 做好的塊，原文與整理好的一一對應；跟現在的口語稿對不上的不算。
    /// 用自己的金鑰做的沒記原文，照 `PolishChunks` 切的就是。
    var tidiedChunks: (sources: [String], drafts: [String]) {
        let drafts = polishedChunks ?? []
        let sources = tidyRound?.sources
            ?? Array(PolishChunks.split(rawText).prefix(drafts.count))
        let isPaired = sources.count == drafts.count
        guard isPaired, TidyPlan.keptCount(of: sources, in: rawText) == sources.count else {
            return ([], [])
        }
        return (sources, drafts)
    }

    /// 接著做的那一輪。整理方式換了就是新的一輪，做好的塊照留，不重扣。
    func openTidyRound(style: PolishStyle) -> TidyRound {
        let done = tidiedChunks
        let stored = tidyRound.flatMap { $0.style == style.rawValue ? $0 : nil }
        var round = stored ?? TidyRound(style: style)
        round.sources = done.sources
        round.drafts = done.drafts
        round.rest = []
        return round
    }

    /// 整理好的塊照舊放 `polishedChunks`，不存兩份。
    mutating func keepTidyRound(_ round: TidyRound) {
        var open = round
        open.drafts = []
        polishedChunks = round.drafts.isEmpty ? nil : round.drafts
        tidyRound = open
    }

    /// 伺服器做到一半，換回自己的金鑰接著做：原文跟著記，不然換回來時塊對不上。
    mutating func noteOwnKeyChunks(_ sources: [String]) {
        guard var round = tidyRound else {
            return
        }
        round.sources = sources
        round.sending = nil
        round.stoppedAt = nil
        tidyRound = round
    }

    /// 口語稿中間插了一段：插入點前面的塊還對得上，留著。
    mutating func keepTidiedPrefix() {
        guard var round = tidyRound, let drafts = polishedChunks else {
            polishedChunks = nil
            return
        }
        round.drafts = drafts
        round.keepPrefix(matching: rawText)
        keepTidyRound(round)
    }

    // MARK: - 前段文字稿接後段口語稿

    /// 額度用完：做好的當文字稿，後面接口語稿。三份稿都是同一份，後段的口語稿不會被當成人改的拿去認詞。
    mutating func applyPartialTidy(_ round: TidyRound, rest: [String], model: String) {
        let remaining = rest.joined()
        applyPolish(
            PolishChunks.join(round.drafts + [remaining]),
            model: model,
            style: round.polishStyle
        )
        var open = round
        open.sources = []
        open.drafts = []
        open.rest = PolishChunks.split(remaining)
        tidyRound = open
    }

    /// 接著整理時存一次進度；`tidied` 是剛做好的那塊。整輪都好了就把記號清掉。
    mutating func keepContinued(
        _ round: TidyRound,
        rest: [String],
        tidied: (piece: String, draft: String)?
    ) {
        if let tidied {
            // 這次按下去第一次動到字之前留一版。
            if round.sources.count == 1 {
                keepReplacedDraft()
            }
            replaceUntidied(tidied.piece, with: tidied.draft)
        }
        guard !rest.isEmpty else {
            tidyRound = nil
            return
        }
        var open = round
        open.sources = []
        open.drafts = []
        open.rest = rest
        tidyRound = open
    }

    /// 三份稿的同一塊一起換，認詞才不會把 AI 的改動當成人改的。找不到那塊就一個字都不動。
    mutating func replaceUntidied(_ piece: String, with tidied: String) {
        guard let draft = draftText,
              let changed = Self.replacing(piece, with: tidied, in: draft)
        else {
            return
        }
        startGrowth()
        let original = originalDraft ?? draft
        let learned = learnedDraft ?? original
        draftText = changed
        originalDraft = Self.replacing(piece, with: tidied, in: original) ?? original
        // 上次看到的那份找不到這塊：寧可少認幾個詞，不拿 AI 的改動去認。
        learnedDraft = Self.replacing(piece, with: tidied, in: learned) ?? changed
        polishedAt = Date()
        updatedAt = Date()
        recordGrowth(isEdit: false)
    }

    /// 接上來的那段還有沒整理的：一起接過來，這篇接著整理時一次做完。接上來時頭尾的空白會被修掉，照修過的記。
    mutating func adoptUntidied(of other: Transcript) {
        guard let theirs = other.tidyRound else {
            return
        }
        var added = theirs.rest
        if other.draftText == nil {
            added = theirs.stoppedAt == nil ? [] : PolishChunks.split(other.rawText)
        }
        added = Self.trimmingEnds(added)
        guard !added.isEmpty else {
            return
        }
        var round = tidyRound ?? theirs
        let isMine = tidyRound != nil
        round.rest = isMine ? round.rest + added : added
        if !isMine {
            round.sources = []
            round.drafts = []
            round.sending = nil
        }
        tidyRound = round
    }

    private static func trimmingEnds(_ chunks: [String]) -> [String] {
        var trimmed = chunks
        if let first = trimmed.first {
            trimmed[0] = String(first.drop(while: \.isWhitespace))
        }
        if var last = trimmed.popLast() {
            while let character = last.last, character.isWhitespace {
                last.removeLast()
            }
            trimmed.append(last)
        }
        return trimmed.filter { !$0.isEmpty }
    }

    /// 逐字找，只有一處才回；找不到、不只一處都是 nil。
    static func onlyRange(of piece: String, in text: String) -> Range<String.Index>? {
        guard !piece.isEmpty, let found = text.range(of: piece, options: .literal) else {
            return nil
        }
        let next = text.index(after: found.lowerBound)
        let again = text.range(of: piece, options: .literal, range: next ..< text.endIndex)
        return again == nil ? found : nil
    }

    private static func replacing(
        _ piece: String,
        with tidied: String,
        in text: String
    ) -> String? {
        guard let range = onlyRange(of: piece, in: text) else {
            return nil
        }
        let left = String(text[..<range.lowerBound])
        let right = String(text[range.upperBound...])
        return left + InsertionPoint.gap(after: left) + tidied
            + InsertionPoint.gap(before: right) + right
    }
}
