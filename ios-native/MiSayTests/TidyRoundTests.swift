@testable import MiSay
import XCTest

/// 走芋音伺服器整理到一半時存的東西（2026-12-25）：舊檔、壞欄位讀不讀得開，下一塊送哪些字，
/// 接著整理換字時蓋不蓋得到人改的字。都是純判斷。
final class TidyRoundTests: XCTestCase {
    // MARK: - 存檔相容

    func test舊的篇沒有這兩欄_照樣讀得開() throws {
        let old = Transcript(durationSeconds: 10, rawText: "口語", polishedChunks: ["甲"])
        let json = try object(old)
        XCTAssertNil(json["savedTidyRound"], "沒有就不多一欄")
        let back = try transcript(from: json)
        XCTAssertNil(back.tidyRound)
        XCTAssertNil(back.repolishRound)
        XCTAssertEqual(back.polishedChunks, ["甲"])
    }

    func test這兩欄壞掉_整篇照樣讀得開_字都在() throws {
        var json = try object(Transcript(durationSeconds: 10, rawText: "口語", draftText: "文字"))
        json["savedTidyRound"] = "不是一包"
        json["savedRepolishRound"] = ["batchID": "壞的"]
        let back = try transcript(from: json)
        XCTAssertNil(back.tidyRound)
        XCTAssertNil(back.repolishRound)
        XCTAssertEqual(back.rawText, "口語")
        XCTAssertEqual(back.draftText, "文字")
        // 解不開的再存一次也不會壞。
        XCTAssertEqual(try transcript(from: object(back)).draftText, "文字")
    }

    func test存進去讀出來一模一樣() throws {
        var round = TidyRound(style: .keepVoice)
        _ = round.prepare("一塊", vocabulary: ["芋音"])
        var saved = Transcript(durationSeconds: 10, rawText: "一塊")
        saved.keepTidyRound(round)
        XCTAssertEqual(try transcript(from: object(saved)).tidyRound, round)
    }

    func test進度檔的新欄位壞掉_轉好的段還在() throws {
        var progress = RecordingTranscriptionJob.Progress()
        progress.segmentTexts[0] = "轉好的"
        let data = try JSONEncoder().encode(progress)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["tidyBatchID"] = "壞的"
        json["tidySending"] = [1]
        json["tidyStoppedAt"] = "昨天"
        let broken = try JSONSerialization.data(withJSONObject: json)
        let back = try JSONDecoder().decode(RecordingTranscriptionJob.Progress.self, from: broken)
        XCTAssertEqual(back.segmentTexts[0], "轉好的")
        XCTAssertEqual(back.transcriptID, progress.transcriptID)
        XCTAssertNil(back.tidyBatchID)
        XCTAssertNil(back.tidySending)
        XCTAssertNil(back.tidyStoppedAt)
    }

    // MARK: - 編號

    func test同一塊沿用同一份_換了詞彙也一樣() {
        var round = TidyRound(style: .heavy)
        let first = round.prepare("甲", vocabulary: ["舊詞"])
        XCTAssertEqual(round.prepare("甲", vocabulary: ["舊詞", "新詞"]), first)
        let second = round.prepare("乙", vocabulary: [])
        XCTAssertNotEqual(second.requestID, first.requestID)
        XCTAssertEqual(second.batchID, first.batchID)
    }

    func test編號不能再用就換_其他錯照舊_額度不夠就丟掉() {
        var round = TidyRound(style: .heavy)
        let first = round.prepare("甲", vocabulary: [])
        round.note(.timedOut)
        XCTAssertEqual(round.sending, first)
        XCTAssertNil(round.stoppedAt, "斷線、逾時不算被拒絕")
        round.note(.server(refusal("cut_off")))
        XCTAssertEqual(round.sending, first)
        XCTAssertNotNil(round.stoppedAt)
        round.note(.server(refusal("already_done")))
        XCTAssertNotEqual(round.sending?.requestID, first.requestID)
        XCTAssertEqual(round.sending?.batchID, first.batchID)
        round.note(.server(refusal("quota")))
        XCTAssertNil(round.sending)
    }

    func test換整理方式是新的一輪_做好的塊照留() {
        let raw = Self.sentences("甲乙丙")
        let chunks = PolishChunks.split(raw)
        var round = TidyRound(style: .keepVoice)
        round.finish(chunks[0], draft: "好了")
        var transcript = Transcript(durationSeconds: 10, rawText: raw)
        transcript.keepTidyRound(round)

        XCTAssertEqual(transcript.openTidyRound(style: .keepVoice), round)
        let changed = transcript.openTidyRound(style: .heavy)
        XCTAssertNotEqual(changed.batchID, round.batchID)
        XCTAssertEqual(changed.drafts, ["好了"])
        XCTAssertEqual(changed.chargedCharacters, 0)
    }

    // MARK: - 下一塊送什麼

    func test切短切在句尾_沒有句尾才硬切_放得下就不切() {
        XCTAssertEqual(TidyPlan.cut("一二。三四。五六。", toCharacters: 7), "一二。三四。")
        XCTAssertEqual(TidyPlan.cut("一二三四五六", toCharacters: 4), "一二三四")
        XCTAssertNil(TidyPlan.cut("一二。", toCharacters: 3))
        XCTAssertNil(TidyPlan.cut("一二。", toCharacters: 0))
        XCTAssertEqual(TidyPlan.cut("一 二。三", toCharacters: 3), "一 二。", "空白不算字")
    }

    func test最後一塊太短併進前一塊_超過上限不併() {
        let long = String(repeating: "字", count: 2000)
        let short = String(repeating: "尾", count: 99)
        let merged = TidyPlan.next(in: [long, short], sending: nil, minCharacters: 100)
        XCTAssertEqual(merged, TidyPlan.Pick(text: long + short, rest: []))
        let plain = TidyPlan.next(in: [long, short], sending: nil, minCharacters: nil)
        XCTAssertEqual(plain, TidyPlan.Pick(text: long, rest: [short]))
        let full = String(repeating: "字", count: 2450)
        let apart = TidyPlan.next(in: [full, short], sending: nil, minCharacters: 100)
        XCTAssertEqual(apart?.text, full)
    }

    func test送到一半的那塊先送_就算現在會切得不一樣() {
        let sending = TidyRequest(text: "甲乙", style: .heavy, vocabulary: [])
        let pick = TidyPlan.next(in: ["甲乙丙", "丁"], sending: sending, minCharacters: 100)
        XCTAssertEqual(pick, TidyPlan.Pick(text: "甲乙", rest: ["丙", "丁"]))
        let gone = TidyPlan.next(in: ["戊"], sending: sending, minCharacters: nil)
        XCTAssertEqual(gone?.text, "戊")
    }

    // MARK: - 前段文字稿接後段口語稿

    func test接著整理_三份稿一起換_不算人改的_留得回上一版() {
        var transcript = partial()
        let piece = transcript.untidiedRest[0]
        var round = transcript.tidyRound ?? TidyRound(style: .heavy)
        round.finish(piece, draft: "後段好了")
        transcript.keepContinued(round, rest: [], tidied: (piece: piece, draft: "後段好了"))

        XCTAssertEqual(transcript.draftText, "前段好了\n\n後段好了")
        XCTAssertNil(transcript.unlearnedEdit, "AI 的改動不拿去認詞")
        XCTAssertNil(transcript.tidyRound)
        XCTAssertEqual(transcript.untidiedCharacters, 0)
        XCTAssertEqual(transcript.versions?.count, 1)
    }

    func test前段手改過_接著整理只換後段_改的字還在也還認得出來() {
        var transcript = partial()
        transcript.draftText = transcript.draftText?.replacingOccurrences(of: "前段", with: "手改")
        let piece = transcript.untidiedRest[0]
        transcript.replaceUntidied(piece, with: "後段好了")
        XCTAssertEqual(transcript.draftText, "手改好了\n\n後段好了")
        XCTAssertEqual(transcript.unlearnedEdit?.from, "前段好了\n\n後段好了")
    }

    func test後段手改過的那塊不送也不換() {
        var transcript = partial()
        XCTAssertEqual(transcript.untidiedCharacters, 1000)
        transcript.draftText = transcript.draftText.map { $0 + "再加一句。" }
        XCTAssertEqual(transcript.untidiedCharacters, 1000, "加在後面，那塊沒動")
        transcript.draftText = transcript.draftText?.replacingOccurrences(of: "丙丙。", with: "丙。")
        XCTAssertFalse(transcript.isPartlyTidied)
        let before = transcript
        transcript.replaceUntidied(Self.sentences("丙"), with: "蓋掉")
        XCTAssertEqual(transcript, before)
    }

    func test補錄那段沒整理完_接回原篇後還能接著整理() {
        var target = Transcript(durationSeconds: 5, rawText: "原本", draftText: "原本。")
        target.append(partial())
        XCTAssertEqual(target.untidiedRest, [Self.sentences("丙")])
        XCTAssertEqual(target.draftText, "原本。\n\n前段好了\n\n" + Self.sentences("丙"))

        var other = Transcript(durationSeconds: 5, rawText: "原本", draftText: "原本。")
        var raw = Transcript(durationSeconds: 5, rawText: "一個字都沒整理。")
        var round = TidyRound(style: .heavy)
        round.stoppedAt = Date()
        raw.keepTidyRound(round)
        other.append(raw)
        XCTAssertEqual(other.untidiedRest, ["一個字都沒整理。"])
    }

    func test整篇換掉就清掉記號() {
        var polished = partial()
        polished.applyPolish("全新", model: "m", style: .heavy)
        XCTAssertNil(polished.savedTidyRound)
        var retranscribed = partial()
        retranscribed.repolishRound = TidyRound(style: .heavy)
        retranscribed.replaceRawText("重轉", possiblyMissing: nil)
        XCTAssertNil(retranscribed.savedTidyRound)
        XCTAssertNil(retranscribed.savedRepolishRound)
    }

    // MARK: - 工具

    /// 每個字一句，一句 1,000 字；兩句剛好一塊。
    static func sentences(_ characters: String) -> String {
        characters.map { String(repeating: $0, count: 999) + "。" }.joined()
    }

    /// 前段（甲乙）整理好、後段（丙）還是口語稿。
    private func partial() -> Transcript {
        let raw = Self.sentences("甲乙丙")
        let chunks = PolishChunks.split(raw)
        var round = TidyRound(style: .heavy)
        round.finish(chunks[0], draft: "前段好了")
        var transcript = Transcript(durationSeconds: 10, rawText: raw)
        transcript.applyPartialTidy(round, rest: Array(chunks.dropFirst()), model: "m")
        return transcript
    }

    private func refusal(_ code: String) -> ServerRefusal {
        ServerRefusal(statusCode: 409, error: code, message: "伺服器的話")
    }

    private func object(_ transcript: Transcript) throws -> [String: Any] {
        let data = try JSONEncoder().encode(transcript)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func transcript(from json: [String: Any]) throws -> Transcript {
        let data = try JSONSerialization.data(withJSONObject: json)
        return try JSONDecoder().decode(Transcript.self, from: data)
    }
}
