@testable import MiSay
import XCTest

/// 2026-12-09 米：「字典感覺都沒啟動」。認詞放寬的三處：ㄢㄤ混的也算像、改寫稿裡改對的字也認、
/// 診斷紀錄分得出「沒看到修改」和「看到了但不算聽錯」。原本的規矩在 `CorrectedWordsTests`。
final class CorrectedWordsReachTests: XCTestCase {
    func testㄢ跟ㄤ混的也算像() {
        XCTAssertTrue(SoundAlike.matches("漿", "鍵"))
        XCTAssertTrue(SoundAlike.matches("豆漿", "豆鍵"))
        XCTAssertTrue(SoundAlike.matches("全良", "全聯"))
        XCTAssertEqual(
            CorrectedWords.find(from: "下午去全良買東西。", to: "下午去全聯買東西。"),
            ["全聯"]
        )
    }

    func test母音不一樣的照舊不像() {
        XCTAssertFalse(SoundAlike.matches("幫", "本"))
        XCTAssertFalse(SoundAlike.matches("王", "文"))
        XCTAssertFalse(SoundAlike.matches("面", "聯"))
        XCTAssertFalse(SoundAlike.matches("高興", "開心"))
    }

    func test看到幾處修改跟認出幾個詞分開算() {
        let rephrased = CorrectedWords.scan(from: "我很高興", to: "我很開心")
        XCTAssertEqual(rephrased.edits, 1)
        XCTAssertEqual(rephrased.words, [])

        let corrected = CorrectedWords.scan(from: "平果好吃，我很高興", to: "蘋果好吃，我很開心")
        XCTAssertEqual(corrected.edits, 2)
        XCTAssertEqual(corrected.words, ["蘋果"])

        XCTAssertEqual(CorrectedWords.scan(from: "一樣", to: "一樣").edits, 0)
    }

    func test改寫來的篇改對的字也認() {
        let source = Transcript(durationSeconds: 10, rawText: "口語")
        let rewrite = TranscriptRewrite(
            kind: RewriteKind.article.rawValue,
            text: "下午去全連買東西。",
            model: "m"
        )
        var derived = Transcript.derived(from: source, rewrite: rewrite)
        XCTAssertNil(derived.unlearnedEdit, "剛改寫好、還沒人改過")

        derived.draftText = "下午去全聯買東西。"
        let edit = derived.unlearnedEdit
        XCTAssertEqual(edit?.from, "下午去全連買東西。")
        XCTAssertEqual(CorrectedWords.find(from: edit?.from ?? "", to: edit?.to ?? ""), ["全聯"])
    }

    func test拆出來的篇改對的字也認() {
        let source = Transcript(durationSeconds: 10, rawText: "口語")
        var piece = Transcript.split(from: source, id: UUID(), title: "買東西", text: "去全連。")
        XCTAssertNil(piece.unlearnedEdit)

        piece.draftText = "去全聯。"
        XCTAssertEqual(piece.unlearnedEdit?.from, "去全連。")
    }
}
