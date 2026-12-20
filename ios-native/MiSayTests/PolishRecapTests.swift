@testable import MiSay
import XCTest

/// 2026-12-20 每次整理的小結：刪了幾個字、補了幾個標點、改了幾處；還有它跟其他狀態的先後、點開比哪兩份。
final class PolishRecapTests: XCTestCase {
    func test純刪的算字_純加的標點算標點() {
        let recap = PolishRecap(PolishDiff(from: "呃我想說那個", to: "我想說那個。"))
        XCTAssertEqual(recap.removedCharacters, 1)
        XCTAssertEqual(recap.addedMarks, 1)
        XCTAssertEqual(recap.changedPlaces, 0)
        XCTAssertEqual(recap.text, "這次：刪了 1 個字、補了 1 個標點")
    }

    func test刪跟加貼在一起算改一處_只加了字也算一處() {
        let replaced = PolishRecap(PolishDiff(from: "今天天氣好", to: "今天天氣糟"))
        XCTAssertEqual(replaced.text, "這次：改了 1 處")
        let extended = PolishRecap(PolishDiff(from: "我去學校", to: "我昨天去學校"))
        XCTAssertEqual(extended.text, "這次：改了 1 處")
    }

    func test一個字都沒改_只換行也算沒改() {
        XCTAssertEqual(
            PolishRecap(PolishDiff(from: "一樣", to: "一樣")).text,
            "這次 AI 一個字都沒改。"
        )
        XCTAssertTrue(PolishRecap(PolishDiff(from: "甲乙", to: "甲\n\n乙")).isUnchanged)
    }

    func test太長的不比() async {
        let long = String(repeating: "字", count: PolishDiff.maxCompareCharacters)
        let tooLong = await PolishRecap.compare(from: long, to: "短")
        XCTAssertNil(tooLong)
        let short = await PolishRecap.compare(from: "呃好", to: "好")
        XCTAssertEqual(short?.removedCharacters, 1)
    }

    func test小結排在一句話後面_漏字提示前面() {
        let recap = PolishRecap(PolishDiff(from: "呃好", to: "好"))
        XCTAssertEqual(kind(note: "先講這句", recap: recap), .note("先講這句"))
        XCTAssertEqual(kind(note: nil, recap: recap), .recap(recap))
        XCTAssertEqual(kind(note: nil, recap: nil), .possiblyMissing([1]))
    }

    func test整篇的小結拿AI剛整理好的那份比_沒整理與接著錄過的不講() {
        var transcript = Transcript(durationSeconds: 1, rawText: "呃好")
        XCTAssertNil(PolishRecap.polishedText(of: transcript))
        transcript.applyPolish("好", model: "m", style: .keepVoice)
        transcript.draftText = "好啊"
        XCTAssertEqual(PolishRecap.polishedText(of: transcript), "好")
        transcript.append(Transcript(durationSeconds: 1, rawText: "補", draftText: "補。"))
        XCTAssertNil(PolishRecap.polishedText(of: transcript))
    }

    func test點開比的就是這一次那兩份() {
        let shown = PolishRecapPair(old: "呃補的", new: "補的。").transcript
        XCTAssertEqual(shown.rawText, "呃補的")
        XCTAssertEqual(shown.originalDraft, "補的。")
        XCTAssertNil(shown.combinedAt)
    }

    @MainActor
    func test學會新詞那句() {
        XCTAssertEqual(
            TranscriptDetailView.learnedNote(["茄記"]),
            "芋音學會了：茄記（從你改的字學到）"
        )
        XCTAssertEqual(
            TranscriptDetailView.learnedNote(["全聯", "豆鍵"]),
            "芋音學會了：全聯、豆鍵（從你改的字學到）"
        )
        XCTAssertNil(TranscriptDetailView.learnedNote([]))
    }

    private func kind(note: String?, recap: PolishRecap?) -> TranscriptStatusStrip.Kind {
        TranscriptStatusStrip.kind(
            isPolishing: false,
            polishFailed: false,
            saveFailed: false,
            note: note,
            recap: recap,
            possiblyMissing: [1]
        )
    }
}
