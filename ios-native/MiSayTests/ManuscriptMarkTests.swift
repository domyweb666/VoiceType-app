@testable import MiSay
import XCTest

/// 2026-12-20 稿子上的手感：補錄範圍、標記跟著挪、小標放哪個空行、打開時捲到哪、跨過字數目標。
final class ManuscriptMarkTests: XCTestCase {
    // MARK: 補錄的範圍

    func test插在中間_只標新的那段_空行不算() {
        let after = "第一段。\n\n補的。\n\n第二段。"
        XCTAssertEqual(added(from: "第一段。\n\n第二段。", to: after), "補的。")
        XCTAssertEqual(added(from: "第一段。", to: "第一段。\n\n補的。"), "補的。")
    }

    func test補的那段跟下一段開頭一樣_不會沾到下一段() {
        let before = "開頭。\n\n我覺得要先做。"
        let after = "開頭。\n\n我覺得可以再等。\n\n我覺得要先做。"
        XCTAssertEqual(added(from: before, to: after), "我覺得可以再等。")
    }

    func test補的那段有emoji_範圍照UTF16算() {
        XCTAssertEqual(added(from: "😀甲", to: "😀甲\n\n😀乙"), "😀乙")
    }

    func test原本是空的_沒有變_都不標() {
        XCTAssertNil(ManuscriptMark.addedRange(from: "", to: "補的。"))
        XCTAssertNil(ManuscriptMark.addedRange(from: " \n", to: "補的。"))
        XCTAssertNil(ManuscriptMark.addedRange(from: "一樣", to: "一樣"))
    }

    // MARK: 打字時跟著挪

    func test前面打字往後挪_後面打字不動_裡面打字變長() {
        XCTAssertEqual(shifted(10, 5, at: 0, removed: "", inserted: "三個字"), range(13, 5))
        XCTAssertEqual(shifted(10, 5, at: 4, removed: "兩個", inserted: ""), range(8, 5))
        XCTAssertEqual(shifted(10, 5, at: 20, removed: "", inserted: "後面"), range(10, 5))
        XCTAssertEqual(shifted(10, 5, at: 12, removed: "", inserted: "中間"), range(10, 7))
    }

    func test貼著頭尾打的字不算剛補的() {
        XCTAssertEqual(shifted(10, 5, at: 10, removed: "", inserted: "頭"), range(11, 5))
        XCTAssertEqual(shifted(10, 5, at: 15, removed: "", inserted: "尾"), range(10, 5))
    }

    func test改到一半只留還在的_整段刪掉就沒有了() {
        XCTAssertEqual(shifted(10, 5, at: 8, removed: "一二三四", inserted: "新"), range(9, 3))
        XCTAssertEqual(shifted(10, 5, at: 13, removed: "一二三四", inserted: "新"), range(10, 3))
        XCTAssertEqual(shifted(10, 5, at: 13, removed: "一二", inserted: "新"), range(10, 4))
        XCTAssertNil(shifted(10, 5, at: 10, removed: "一二三四五", inserted: ""))
        XCTAssertNil(shifted(10, 5, at: 9, removed: "一二三四五六七", inserted: "換掉"))
    }

    // MARK: 小標放哪

    func test剛補的_先放上面的空行_沒有才放下面() {
        XCTAssertEqual(slot(of: "乙", in: "甲\n\n乙\n\n丙"), 2)
        XCTAssertEqual(slot(of: "乙", in: "甲\n乙\n\n丙"), 4)
        XCTAssertEqual(slot(of: "乙", in: "甲\n乙\n"), 4)
        XCTAssertNil(slot(of: "乙", in: "甲\n乙\n丙"))
    }

    func test上次停在這裡_放下面的空行_沒有就放行尾() {
        XCTAssertEqual(ManuscriptMark.resumeSlot(at: 1, in: "甲乙\n\n丙"), .blankLine(3))
        XCTAssertEqual(ManuscriptMark.resumeSlot(at: 1, in: "甲乙\n丙"), .lineEnd(2))
        XCTAssertEqual(ManuscriptMark.resumeSlot(at: 2, in: "甲乙"), .lineEnd(2))
        XCTAssertEqual(ManuscriptMark.resumeSlot(at: 3, in: "甲乙\n"), .blankLine(3))
        XCTAssertEqual(ManuscriptMark.resumeSlot(at: 99, in: "甲乙"), .lineEnd(2))
    }

    // MARK: 打開時捲到哪

    func test夠長又找得到才捲() {
        let filler = String(repeating: "字", count: ManuscriptMark.resumeMinimumCharacters)
        let text = "😀開頭。\n\n" + filler
        let point = InsertionPoint(offset: 4, in: text)
        XCTAssertEqual(ManuscriptMark.resumeOffset(of: point, in: text), 5, "emoji 佔兩格")
        XCTAssertNil(ManuscriptMark.resumeOffset(of: nil, in: text))
        XCTAssertNil(ManuscriptMark.resumeOffset(of: point, in: "😀開頭。\n\n太短"))
        XCTAssertNil(ManuscriptMark.resumeOffset(of: point, in: filler), "那附近的字不見了")
        let empty = InsertionPoint(offset: 0, in: "")
        XCTAssertNil(ManuscriptMark.resumeOffset(of: empty, in: text), "刪光那次記的不算")
    }

    func test上次改到哪_存得進去_舊檔沒有這欄照讀_重新整理就清掉() throws {
        var transcript = Transcript(durationSeconds: 1, rawText: "口語", draftText: "文字稿。")
        let old = try JSONEncoder().encode(transcript)
        XCTAssertNil(try JSONDecoder().decode(Transcript.self, from: old).lastEditPoint)

        let point = InsertionPoint(offset: 2, in: "文字稿。")
        transcript.lastEditPoint = point
        let data = try JSONEncoder().encode(transcript)
        XCTAssertEqual(try JSONDecoder().decode(Transcript.self, from: data).lastEditPoint, point)

        var polished = transcript
        polished.applyPolish("新的。", model: "m", style: .heavy)
        XCTAssertNil(polished.lastEditPoint)
        transcript.replaceRawText("重轉", possiblyMissing: nil)
        XCTAssertNil(transcript.lastEditPoint)
    }

    @MainActor
    func test在上次改字的地方補錄_下次打開回到補的那段後面() throws {
        let text = "第一段寫到這裡，後面還有一些字。\n\n第二段。"
        let added = Transcript(durationSeconds: 1, rawText: "補", draftText: "補進來的。")
        for distance in [0, 3] {
            var target = Transcript(durationSeconds: 1, rawText: "口語", draftText: text)
            target.lastEditPoint = InsertionPoint(offset: 7, in: text)
            let insertion = InsertionPoint(offset: 7 + distance, in: text)
            XCTAssertFalse(TranscriptionQueue.append(added, to: &target, at: insertion))
            let offset = try XCTUnwrap(target.lastEditPoint?.resolvedOffset(in: target.displayText))
            let passed = String(target.displayText.prefix(offset))
            XCTAssertTrue(passed.contains("補進來的。"), "停在補的那段後面")
            XCTAssertFalse(passed.contains("還有一些字"))
        }
    }

    func test補錄離上次改的地方很遠_位置照舊() {
        let text = "開頭這裡改過。" + String(repeating: "字", count: 60) + "結尾"
        let point = InsertionPoint(offset: 7, in: text)
        XCTAssertEqual(point.movedPast(insertionFrom: text, to: text + "\n\n補的"), point)
    }

    // MARK: 字數目標

    func test打字跨過目標才算_本來就到了不算() {
        XCTAssertTrue(GoalProgress.crosses(from: 999, to: 1000, goal: 1000))
        XCTAssertTrue(GoalProgress.crosses(from: 990, to: 1010, goal: 1000))
        XCTAssertFalse(GoalProgress.crosses(from: 1000, to: 1001, goal: 1000))
        XCTAssertFalse(GoalProgress.crosses(from: 1001, to: 999, goal: 1000))
        XCTAssertFalse(GoalProgress.crosses(from: 10, to: 11, goal: 1000))
    }

    func test細條最多填滿_掉回以下就不算到() {
        XCTAssertEqual(GoalProgress(count: 500, goal: 1000).fraction, 0.5)
        XCTAssertEqual(GoalProgress(count: 2000, goal: 1000).fraction, 1)
        XCTAssertTrue(GoalProgress(count: 1000, goal: 1000).isReached)
        XCTAssertFalse(GoalProgress(count: 999, goal: 1000).isReached)
    }

    // MARK: 幫手

    private func added(from before: String, to after: String) -> String? {
        ManuscriptMark.addedRange(from: before, to: after)
            .map { (after as NSString).substring(with: $0) }
    }

    private func range(_ location: Int, _ length: Int) -> NSRange {
        NSRange(location: location, length: length)
    }

    private func shifted(
        _ location: Int,
        _ length: Int,
        at editLocation: Int,
        removed: String,
        inserted: String
    ) -> NSRange? {
        ManuscriptMark.shifted(
            range(location, length),
            by: EditHistory.Change(location: editLocation, removed: removed, inserted: inserted)
        )
    }

    private func slot(of part: String, in text: String) -> Int? {
        let content = text as NSString
        return ManuscriptMark.labelSlot(for: content.range(of: part), in: content)
    }
}
