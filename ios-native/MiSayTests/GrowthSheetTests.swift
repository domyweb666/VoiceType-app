@testable import MiSay
import XCTest

/// 2026-12-20「這篇一路長大」那張頁與改寫卡片：列出哪幾列、改了幾處、折線畫在哪、卡上的字。
@MainActor
final class GrowthSheetTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    func test幾列數字_零的不寫() {
        var transcript = Transcript(durationSeconds: 60, rawText: "口語")
        transcript.applyPolish("第一段。", model: "m", style: .keepVoice)
        XCTAssertEqual(GrowthSheet.rows(for: transcript, changedPlaces: 0), [
            GrowthSheet.Row(title: "錄了", value: "1 段"),
            GrowthSheet.Row(title: "整理過", value: "1 次"),
        ])
        _ = TranscriptionQueue.append(added(), to: &transcript, at: nil)
        XCTAssertEqual(GrowthSheet.rows(for: transcript, changedPlaces: 126), [
            GrowthSheet.Row(title: "錄了", value: "2 段"),
            GrowthSheet.Row(title: "中途補錄", value: "1 次"),
            GrowthSheet.Row(title: "整理過", value: "2 次"),
            GrowthSheet.Row(title: "自己改了", value: "126 處"),
        ])
        XCTAssertEqual(GrowthSheet.rows(for: draft("自己打的"), changedPlaces: nil), [])
    }

    func test改了幾處_連在一起的刪與加算一處() {
        XCTAssertEqual(places("今天去全連買菜", "今天去全聯買菜"), 1)
        XCTAssertEqual(places("今天去全連買菜很開心", "昨天去全連買菜很難過"), 2)
        XCTAssertEqual(places("第一段。", "第一段。\n\n加一段。\n\n再一段。"), 1, "一次貼兩段算一處")
        XCTAssertEqual(places("第一句 第二句", "第一句\n第二句"), 0, "只動排版不算")
        XCTAssertEqual(places("一樣", "一樣"), 0)
    }

    func test折線從零算高度_少於兩點不畫() {
        let size = CGSize(width: 100, height: 50)
        XCTAssertEqual(GrowthLine.points(for: [50, 25, 100], in: size), [
            CGPoint(x: 0, y: 25),
            CGPoint(x: 50, y: 37.5),
            CGPoint(x: 100, y: 0),
        ])
        XCTAssertEqual(GrowthLine.points(for: [5], in: size), [])
        XCTAssertEqual(GrowthLine.points(for: [0, 0], in: size), [])
    }

    func test改寫卡上的字_串文寫幾則_拆出來的不放() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let parts = DateComponents(year: 2026, month: 12, day: 18, hour: 9)
        let day = try XCTUnwrap(calendar.date(from: parts))
        let source = draft("原篇")
        let script = rewritten("videoScript", "四個字喔", from: source, at: day)
        let card = RewriteCard(script, calendar: calendar)
        XCTAssertEqual(card.name, "口播稿")
        XCTAssertEqual(card.details, "12/18・4 字")
        XCTAssertEqual(card.spoken, "口播稿，12 月 18 日，4 字")

        let threads = rewritten("threads", "1/ 甲\n2/ 乙", from: source, at: day)
        XCTAssertEqual(RewriteCard(threads, calendar: calendar).details, "12/18・2 則")
        XCTAssertEqual(RewriteCard.name(forStored: "newsletter"), "電子報")

        let piece = Transcript.split(from: source, id: UUID(), title: "拆", text: "拆的")
        var pages = TranscriptDetailView.DerivedPages()
        pages.refresh(sourceID: source.id, from: [source, script, piece])
        XCTAssertEqual(pages.cards.map(\.id), [script.id])
        pages.markDeleted(script.id)
        XCTAssertEqual(pages.cards, [])
    }

    // MARK: 幫手

    private func draft(_ text: String) -> Transcript {
        Transcript(
            createdAt: start,
            durationSeconds: 0,
            rawText: "",
            draftText: text,
            updatedAt: start
        )
    }

    private func added() -> Transcript {
        Transcript(durationSeconds: 30, rawText: "口語補", draftText: "補的。")
    }

    private func places(_ old: String, _ new: String) -> Int {
        PolishDiff(from: old, to: new).changedPlaceCount
    }

    private func rewritten(
        _ kind: String,
        _ text: String,
        from source: Transcript,
        at date: Date
    ) -> Transcript {
        let rewrite = TranscriptRewrite(
            kind: kind,
            text: text,
            model: "m",
            createdAt: date,
            instruction: nil
        )
        return Transcript.derived(from: source, rewrite: rewrite)
    }
}
