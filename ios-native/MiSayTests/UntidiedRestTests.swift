@testable import MiSay
import XCTest

/// 後段剩下的短塊跟文字稿別處一模一樣時，認不認得出是哪一處（2026-12-25）。都是純判斷。
final class UntidiedRestTests: XCTestCase {
    private let short = "謝謝。"

    func test前段也有一樣的字_最後那塊照樣要整理_只換最後一處() {
        var transcript = partial("開場先說謝謝。", rest: short)
        XCTAssertEqual(transcript.untidiedRest, [short])
        XCTAssertEqual(transcript.untidiedCharacters, DictationStats.countCharacters(short))
        finish(short, as: "感謝。", rest: [], in: &transcript)
        XCTAssertEqual(transcript.draftText, "開場先說謝謝。\n\n感謝。")
        XCTAssertNil(transcript.unlearnedEdit, "AI 的改動不拿去認詞")
        XCTAssertNil(transcript.tidyRound)
    }

    func test一塊一塊做_整理好的那塊也出現一樣的字_還是換最後一處() {
        let long = TidyRoundTests.sentences("甲乙")
        var transcript = partial("開場先說謝謝。", rest: long + short)
        XCTAssertEqual(transcript.untidiedRest, [long, short])
        finish(long, as: "中間謝謝。", rest: [short], in: &transcript)
        XCTAssertEqual(transcript.untidiedRest, [short])
        finish(short, as: "感謝。", rest: [], in: &transcript)
        XCTAssertEqual(transcript.draftText, "開場先說謝謝。\n\n中間謝謝。\n\n感謝。")
    }

    func test最後那塊被手改過_不換到前面一樣的字() {
        var transcript = partial("開場先說謝謝。", rest: short)
        transcript.draftText = "開場先說謝謝。\n\n謝謝各位。"
        assertUntouched(transcript)
        transcript.draftText = "開場先說謝謝。"
        assertUntouched(transcript)
    }

    func test人在後面又打了一樣的字_只換原來那處() {
        var transcript = partial("開場先說謝謝。", rest: short)
        transcript.draftText = transcript.draftText.map { $0 + "\n\n" + short }
        XCTAssertEqual(transcript.untidiedRest, [short])
        transcript.replaceUntidied(short, with: "感謝。")
        XCTAssertEqual(transcript.draftText, "開場先說謝謝。\n\n感謝。\n\n謝謝。")
    }

    func test前面遠處手改過_還認得最後那塊() {
        let filler = String(repeating: "字", count: InsertionPoint.contextLength) + "。"
        var transcript = partial("開場先說謝謝。" + filler, rest: short)
        transcript.draftText = transcript.draftText?
            .replacingOccurrences(of: "開場先說", with: "一開始就說")
        XCTAssertEqual(transcript.untidiedRest, [short])
        transcript.replaceUntidied(short, with: "感謝。")
        XCTAssertEqual(transcript.draftText, "一開始就說謝謝。" + filler + "\n\n感謝。")
    }

    func test後面接了整理好的補錄_認不出來就不動補錄的字() {
        var transcript = partial("開場先說謝謝。", rest: short)
        transcript.append(Transcript(durationSeconds: 5, rawText: "補", draftText: "補充，謝謝。"))
        assertUntouched(transcript)
    }

    // MARK: - 工具

    private func partial(_ tidied: String, rest: String) -> Transcript {
        var round = TidyRound(style: .heavy)
        round.finish("前段口語。", draft: tidied)
        var transcript = Transcript(durationSeconds: 10, rawText: "前段口語。" + rest)
        transcript.applyPartialTidy(round, rest: [rest], model: "m")
        return transcript
    }

    private func finish(
        _ piece: String,
        as draft: String,
        rest: [String],
        in transcript: inout Transcript
    ) {
        var round = transcript.tidyRound ?? TidyRound(style: .heavy)
        round.finish(piece, draft: draft)
        transcript.keepContinued(round, rest: rest, tidied: (piece: piece, draft: draft))
    }

    private func assertUntouched(_ transcript: Transcript, line: UInt = #line) {
        XCTAssertEqual(transcript.untidiedRest, [], line: line)
        var changed = transcript
        changed.replaceUntidied(short, with: "蓋掉")
        XCTAssertEqual(changed, transcript, line: line)
    }
}
