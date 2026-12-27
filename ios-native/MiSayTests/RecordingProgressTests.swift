@testable import MiSay
import XCTest

/// 整理中的弧線走到幾成（2026-12-27 米：「用 E 地平線」）：只准用流水真的回報的，不能假裝在走。
final class RecordingProgressTests: XCTestCase {
    func test還沒開始_沒有資料_停在零() {
        let waiting = progress([.waiting])
        XCTAssertEqual(waiting.share, 0)
        XCTAssertEqual(waiting.stepTitle, "轉成文字")
        XCTAssertNil(waiting.stepDetail)
        XCTAssertEqual(progress([]).share, 0)
    }

    func test正在轉的那段不知道轉了幾成_不算進去() {
        XCTAssertEqual(progress([.working]).share, 0)
        let second = progress([.done, .working, .waiting], segment: "第 2／3 段")
        XCTAssertEqual(second.share, 0.25)
        XCTAssertEqual(second.stepDetail, "第 2／3 段")
        XCTAssertEqual(second.transcriptionDetail, "第 2／3 段")
        XCTAssertEqual(second.polishDetail, "轉完才開始")
    }

    func test潤飾中停在最後一份之前_不會畫滿() {
        let polishing = progress([.done, .done, .done], isPolishing: true)
        XCTAssertEqual(polishing.share, 0.75)
        XCTAssertEqual(polishing.stepTitle, "潤飾中")
        XCTAssertEqual(polishing.stepDetail, "文字已經轉好了")
        XCTAssertEqual(polishing.transcriptionDetail, "轉好了")
        XCTAssertEqual(polishing.polishDetail, "潤飾中")
        XCTAssertEqual(progress([.done], isPolishing: true).share, 0.5)
    }

    func test只往前走_流水歸零時停在原地() {
        let polishing = progress([.done], isPolishing: true)
        XCTAssertEqual(polishing.advanced(to: progress([.waiting])), polishing)
        let first = progress([.working, .waiting], segment: "第 1／2 段")
        XCTAssertEqual(progress([.waiting]).advanced(to: first), first)
        XCTAssertEqual(first.advanced(to: polishing), polishing)
    }

    private func progress(
        _ cells: [RecordingResultView.ProgressCell],
        segment: String? = nil,
        isPolishing: Bool = false
    ) -> RecordingProgress {
        RecordingProgress(cells: cells, segment: segment, isPolishing: isPolishing)
    }
}
