import Foundation

/// 額度不夠，還差多少（`TranscriptionQueue.Outcome.outOfAllowance`）。
struct TidyShortage: Equatable {
    enum Plan: Equatable {
        case free
        case plus
    }

    let plan: Plan
    /// 還沒整理的要多少、還剩多少：Plus 是點數，免費是字數。伺服器沒講就是 nil。
    let need: Int?
    let left: Int?
    /// 下次什麼時候又有得用。
    let nextAt: Date?
    /// 回來的那一篇整理好幾個字、還有幾個字沒整理。`tidiedCharacters` 是 0 就是一個字都沒整理。
    /// 再整理一次、有文字稿的重轉，文字稿沒動，也算 0。
    var tidiedCharacters = 0
    var untidiedCharacters = 0

    init(plan: Plan, need: Int?, left: Int?, nextAt: Date?) {
        self.plan = plan
        self.need = need
        self.left = left
        self.nextAt = nextAt
    }

    /// `left` 有給的話是切短再送成功之後剩的，比拒絕那時的新。
    init(refusal: ServerRefusal, left: Int? = nil) {
        self.init(
            plan: refusal.unit == "points" ? .plus : .free,
            need: refusal.need,
            left: left ?? refusal.left,
            nextAt: refusal.nextAt
        )
    }

    func counting(_ transcript: Transcript) -> TidyShortage {
        var counted = self
        counted.untidiedCharacters = transcript.untidiedCharacters
        guard transcript.draftText != nil || transcript.polishedChunks != nil else {
            return counted
        }
        let all = DictationStats.countCharacters(transcript.rawText)
        counted.tidiedCharacters = max(0, all - counted.untidiedCharacters)
        return counted
    }
}

/// 走芋音伺服器一塊一塊整理，跑到哪（2026-12-25）。送出去在 `TranscriptionQueue+Tidy`。
struct TidyRun {
    enum End {
        case done
        case short(TidyShortage)
        case consentRequired
        case failed(OpenAIClient.Failure)
        /// 進度存不進去：沒存好編號就不送，不然被關掉再開會多扣一次。
        case notSaved
    }

    /// 剛做完什麼，要存。
    enum Step {
        case sending
        case tidied(piece: String, draft: String)
        case stopped
    }

    var round: TidyRound
    /// 還沒做的塊，正在送的那塊也還在裡面。
    var rest: [String]
    /// 只寫進診斷紀錄。
    let label: String
    /// 全部做完才會換上去的（再整理一次、重轉）：額度不夠整份就不開始，不切短，免得扣了卻看不到。
    var isWholeOnly = false
    /// 剩下的塊在文字稿裡是連著的，最後一塊太短才併得進前一塊。
    var isContiguous = true
    /// 免費字數不夠，最前面那塊是照剩下的字數切短的：送完就停。
    var shortened: ServerRefusal?

    /// 整份原文。上次做好、原文還對得上的塊沿用。
    init(resuming round: TidyRound, of text: String, label: String, isWholeOnly: Bool = false) {
        var open = round
        open.keepPrefix(matching: text)
        self.round = open
        rest = TidyPlan.rest(of: text, after: open.sources)
        self.label = label
        self.isWholeOnly = isWholeOnly
    }

    /// 文字稿後段那幾塊。
    init(continuing round: TidyRound, of transcript: Transcript, label: String) {
        let untidied = transcript.untidiedRest
        self.round = round
        rest = untidied
        self.label = label
        isContiguous = transcript.holdsUntidied(untidied.joined(), before: [])
        guard let sending = round.sending else {
            return
        }
        // 送到一半的那塊在文字稿裡被改過：不能換，也就不用等它。
        let others = TidyPlan.dropping(sending.text, from: untidied)
        let isHeld = others.map { transcript.holdsUntidied(sending.text, before: $0) }
        if isHeld != true {
            self.round.sending = nil
        }
    }

    /// 上次送到一半的那塊還要先接回來。
    var isResending: Bool {
        guard let sending = round.sending else {
            return false
        }
        return TidyPlan.dropping(sending.text, from: rest) != nil
    }

    /// 只有空白的塊不送，伺服器不收。
    mutating func skipBlanks() {
        while let first = rest.first, Transcript.isBlank(first), !isResending {
            round.sources.append(first)
            round.drafts.append("")
            rest.removeFirst()
        }
    }

    func next(minCharacters: Int?) -> TidyPlan.Pick? {
        let canJoin = isContiguous && shortened == nil
        return TidyPlan.next(
            in: rest,
            sending: round.sending,
            minCharacters: canJoin ? minCharacters : nil
        )
    }

    /// 免費字數不夠這塊：照剩下的切短，回 true 就再送一次。只切一次。
    mutating func shorten(_ pick: TidyPlan.Pick, after refusal: ServerRefusal) -> Bool {
        guard !isWholeOnly, shortened == nil, refusal.unit == "chars", let left = refusal.left,
              let head = TidyPlan.cut(pick.text, toCharacters: left)
        else {
            return false
        }
        rest = [head, String(pick.text.dropFirst(head.count))] + pick.rest
        shortened = refusal
        return true
    }

    /// 開始之前先比：Plus 不夠整份就不送；免費剩 0 不送，要整份的不夠整份也不送。
    func shortage(before status: ServerStatus) -> TidyShortage? {
        let characters = DictationStats.countCharacters(rest.joined())
        guard characters > 0 else {
            return nil
        }
        guard status.isPlus else {
            let left = status.free.leftChars
            guard left <= 0 || (isWholeOnly && left < characters) else {
                return nil
            }
            let resetsAt = Date(timeIntervalSince1970: status.free.resetsAt)
            return TidyShortage(plan: .free, need: characters, left: left, nextAt: resetsAt)
        }
        guard let left = status.points?.left,
              let price = status.rules.prices[PlusRules.Feature.tidy.rawValue]
        else {
            return nil
        }
        let charged = round.chargedCharacters
        let paid = charged > 0 ? price.points(forCharacters: charged) : 0
        let need = price.points(forCharacters: charged + characters) - paid
        guard need > left else {
            return nil
        }
        let nextAt = status.nextGrant.map { Date(timeIntervalSince1970: $0.at) }
        return TidyShortage(plan: .plus, need: need, left: left, nextAt: nextAt)
    }
}
