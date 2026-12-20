@testable import MiSay
import XCTest

/// 2026-12-20「這篇一路長大」：什麼時候記、舊稿怎麼補、每條存檔路徑帶不帶得到。
@MainActor
final class TranscriptGrowthTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    // MARK: 存檔

    func test舊檔沒有新欄位讀得到_記了存回去再讀一樣() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let old = try encoder.encode(draft("五個字的稿"))
        let text = try XCTUnwrap(String(bytes: old, encoding: .utf8))
        XCTAssertFalse(text.contains("growth"), "沒記過就不多寫一欄，跟以前的檔一樣")
        XCTAssertFalse(text.contains("extraPolishCount"))

        var loaded = try decoder.decode(Transcript.self, from: old)
        XCTAssertNil(loaded.growth)
        XCTAssertNil(loaded.extraPolishCount)
        loaded.startGrowth()
        edit(&loaded, to: "改成八個字的稿子", at: 3600)
        loaded.extraPolishCount = 2
        let saved = try decoder.decode(Transcript.self, from: encoder.encode(loaded))
        XCTAssertEqual(saved, loaded)
        XCTAssertEqual(saved.growth?.map(\.characters), [5, 8])
    }

    // MARK: 什麼時候記

    func test十分鐘內連著打算一點_連寫很久會有好幾點() {
        var transcript = draft("")
        edit(&transcript, to: "一", at: 0)
        edit(&transcript, to: "一二", at: 300)
        edit(&transcript, to: "一二三", at: 599)
        XCTAssertEqual(transcript.growth?.map(\.characters), [3])
        XCTAssertEqual(transcript.growth?.first?.date, start)
        edit(&transcript, to: "一二三四", at: 600)
        XCTAssertEqual(transcript.growth?.map(\.characters), [3, 4])
    }

    func test整理完馬上改字_整理那一點留著() {
        var transcript = Transcript(durationSeconds: 10, rawText: "口語")
        transcript.applyPolish("整理好", model: "m", style: .keepVoice)
        transcript.draftText = "整理好了"
        transcript.recordGrowth(isEdit: true)
        XCTAssertEqual(transcript.growth?.map(\.characters), [3, 4])
        XCTAssertEqual(transcript.growth?.map(\.isEdit), [false, true])
    }

    func test空白換行不算字_刪光不記() {
        var transcript = draft("")
        edit(&transcript, to: " \n", at: 0)
        XCTAssertNil(transcript.growth)
        edit(&transcript, to: "一 二\n\n三", at: 0)
        edit(&transcript, to: "", at: 3600)
        XCTAssertEqual(transcript.growth?.map(\.characters), [3])
    }

    func test超過六十點從中間抽_頭尾都在() {
        let points = (0 ... Transcript.maxGrowthPoints).map {
            GrowthPoint(date: start, characters: $0 + 1, isEdit: true)
        }
        XCTAssertEqual(Transcript.prunedGrowth(Array(points.dropLast())).count, 60)
        let pruned = Transcript.prunedGrowth(points)
        XCTAssertEqual(pruned.count, 31)
        XCTAssertEqual(pruned.first, points.first)
        XCTAssertEqual(pruned.last, points.last)
        // 點數是雙數時，最後一點也不能被抽掉。
        let even = points + [GrowthPoint(date: start, characters: 99, isEdit: true)]
        XCTAssertEqual(Transcript.prunedGrowth(even).last?.characters, 99)
    }

    // MARK: 舊稿

    func test舊稿用AI那份與版本紀錄補_剛留過版不會重複() {
        var transcript = draft("現在有七個字")
        transcript.originalDraft = "兩字"
        transcript.polishedAt = start.addingTimeInterval(-7200)
        transcript.versions = [
            DraftVersion(savedAt: start.addingTimeInterval(-3600), text: "四個字喔"),
        ]
        XCTAssertEqual(transcript.growthPoints.map(\.characters), [2, 4, 6])
        transcript.keepVersion(now: start)
        XCTAssertEqual(transcript.growthPoints.map(\.characters), [2, 4, 6])

        transcript.startGrowth()
        let recorded = transcript.growth
        XCTAssertEqual(recorded?.map(\.characters), [2, 4, 6])
        transcript.versions = nil
        transcript.startGrowth()
        XCTAssertEqual(transcript.growth, recorded, "有紀錄了就不再補")
    }

    func test只有一點的稿_最後一點一定是現在的字數() {
        var transcript = draft("三個字")
        XCTAssertEqual(transcript.growthPoints.map(\.characters), [3])
        transcript.startGrowth()
        transcript.draftText = "變成五個"
        XCTAssertEqual(transcript.growthPoints.map(\.characters), [3, 4])
    }

    // MARK: 整理、重轉、補錄

    func test整理過幾次_再整理與重轉都算_紀錄不斷() {
        var transcript = Transcript(durationSeconds: 10, rawText: "口語")
        XCTAssertEqual(transcript.polishCount, 0)
        transcript.applyPolish("一二", model: "m", style: .keepVoice)
        XCTAssertEqual(transcript.polishCount, 1)
        XCTAssertNil(transcript.extraPolishCount)
        transcript.applyRepolish("一二三", model: "m", style: .heavy)
        XCTAssertEqual(transcript.polishCount, 2)

        transcript.replaceRawText("重轉", possiblyMissing: nil)
        XCTAssertEqual(transcript.polishCount, 2, "還沒重新整理，先不多算")
        transcript.applyPolish("一二三四", model: "m", style: .heavy)
        XCTAssertEqual(transcript.polishCount, 3)
        XCTAssertEqual(transcript.growth?.map(\.characters), [2, 3, 4])
    }

    func test流水存檔前換上人改的_這次整理的紀錄還在() {
        var stored = Transcript(durationSeconds: 10, rawText: "口語")
        stored.applyPolish("一二", model: "m", style: .keepVoice)
        stored.title = "標題"
        var working = stored
        working.title = nil
        working.replaceRawText("重轉", possiblyMissing: nil)
        working.keepUserFields(from: stored)
        working.applyPolish("一二三", model: "m", style: .keepVoice)
        working.keepUserFields(from: stored)
        XCTAssertEqual(working.title, "標題")
        XCTAssertEqual(working.growth?.map(\.characters), [2, 3])
        XCTAssertEqual(working.polishCount, 2)
    }

    func test補錄記一點_錄了幾段_錄的稿與自己打的稿分得出來() {
        var recorded = Transcript(durationSeconds: 60, rawText: "口語")
        recorded.applyPolish("第一段。", model: "m", style: .keepVoice)
        XCTAssertEqual(recorded.recordingCount, 1)
        XCTAssertFalse(TranscriptionQueue.append(added(), to: &recorded, at: nil))
        XCTAssertEqual(recorded.growth?.map(\.characters), [4, 7])
        XCTAssertEqual(recorded.recordingCount, 2)
        XCTAssertEqual(recorded.addedRecordingCount, 1)
        XCTAssertEqual(recorded.polishCount, 2, "補錄那段自己也整理過一次")

        var written = Transcript.blankDraft(at: start)
        edit(&written, to: "自己打的", at: 0)
        XCTAssertEqual(written.recordingCount, 0)
        XCTAssertFalse(TranscriptionQueue.append(added(), to: &written, at: nil))
        XCTAssertEqual(written.recordingCount, 1)
        XCTAssertEqual(written.growth?.map(\.characters), [4, 7])

        var unpolished = Transcript(
            createdAt: start,
            durationSeconds: 60,
            rawText: "沒整理",
            updatedAt: start
        )
        XCTAssertFalse(TranscriptionQueue.append(added(), to: &unpolished, at: nil))
        XCTAssertEqual(unpolished.recordingCount, 2)
        XCTAssertEqual(unpolished.growth?.map(\.characters), [3, 6])
        XCTAssertNil(unpolished.draftText, "原篇還沒整理，接了整理好的補錄也不算整理過")
        XCTAssertEqual(unpolished.rawText, "沒整理\n\n口語補")
    }

    func test合併出來的是新的一篇_數不出幾段就不寫() throws {
        var first = Transcript(createdAt: start, durationSeconds: 60, rawText: "口語")
        first.applyPolish("第一段。", model: "m", style: .keepVoice)
        let merged = try XCTUnwrap(Transcript.merged([first, added()]))
        XCTAssertNil(merged.growth)
        XCTAssertEqual(merged.growthPoints.map(\.characters), [7])
        XCTAssertEqual(GrowthSheet.rows(for: merged, changedPlaces: nil), [])
    }

    func test合併過的稿再補錄_還是數不出幾段就不寫() throws {
        var first = Transcript(createdAt: start, durationSeconds: 60, rawText: "口語")
        first.applyPolish("第一段。", model: "m", style: .keepVoice)
        var merged = try XCTUnwrap(Transcript.merged([first, added()]))
        for _ in 0 ..< 2 {
            XCTAssertFalse(TranscriptionQueue.append(added(), to: &merged, at: nil))
            XCTAssertEqual(merged.recordingCount, 0)
            XCTAssertEqual(merged.polishCount, 0)
        }
        let data = try JSONEncoder().encode(merged)
        let loaded = try JSONDecoder().decode(Transcript.self, from: data)
        XCTAssertEqual(loaded.recordingCount, 0, "存回去再讀還是不寫")
    }

    func test同一篇兩份合起來_紀錄跟著最後改的那份_沒有才用另一份() {
        var older = draft("舊的")
        older.startGrowth()
        older.extraPolishCount = 1
        var newer = older
        newer.draftText = "新的稿"
        newer.updatedAt = start.addingTimeInterval(60)
        newer.growth = nil
        newer.extraPolishCount = nil
        let filled = newer.combined(with: older)
        XCTAssertEqual(filled.growth, older.growth)
        XCTAssertEqual(filled.extraPolishCount, 1)
        XCTAssertEqual(filled.growthPoints.map(\.characters), [2, 3])

        newer.startGrowth()
        let kept = older.combined(with: newer)
        XCTAssertEqual(kept.growth, newer.growth)
        XCTAssertNil(kept.extraPolishCount)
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

    private func edit(_ transcript: inout Transcript, to text: String, at seconds: Double) {
        transcript.draftText = text
        transcript.recordGrowth(isEdit: true, now: start.addingTimeInterval(seconds))
    }
}
