@testable import MiSay
import XCTest

/// 2026-12-21 補錄過的篇，一個字都沒轉出來的那一段錄音不准清：那是它僅剩的一份。
/// 照真的接法接、存進存檔再讀回來清，看檔案還在不在。只准在模擬器跑：會清掉文字稿資料夾。
@MainActor
final class BlankRecordingPurgeTests: XCTestCase {
    private let store = TranscriptStore()
    private let directory = FileManager.default.temporaryDirectory
        .appending(
            path: "BlankRecordingPurgeTests-\(UUID().uuidString)",
            directoryHint: .isDirectory
        )
    private var retained: RetainedRecordings {
        RetainedRecordings(directory: directory)
    }

    override func setUpWithError() throws {
        try? FileManager.default.removeItem(at: store.directoryURL())
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: store.directoryURL())
        try? FileManager.default.removeItem(at: directory)
    }

    func test原篇空白_補錄有字_只留原篇那段() throws {
        let saved = try append("補的。", to: spoken(" \n "))
        try purgeAfterMonth()
        XCTAssertTrue(retained.exists(for: saved.original))
        XCTAssertFalse(retained.exists(for: saved.added))
    }

    func test原篇有字_補錄空白_只留補錄那段() throws {
        let saved = try append(" \n ", to: spoken("原本的。"))
        try purgeAfterMonth()
        XCTAssertFalse(retained.exists(for: saved.original))
        XCTAssertTrue(retained.exists(for: saved.added))
    }

    func test原篇有文字稿_補錄空白_留補錄那段_空間不夠也留() throws {
        let saved = try append("", to: polished("原本的。"))
        try purgeAfterMonth()
        try purgeAfterMonth(availableBytes: 10)
        XCTAssertFalse(retained.exists(for: saved.original))
        XCTAssertTrue(retained.exists(for: saved.added))
    }

    func test原篇空白_補錄後整篇整理好_原篇那段還是留() throws {
        let saved = try append("補的。", to: spoken(""))
        try store.update(id: saved.original) {
            $0.applyPolish("稿。", model: "m", style: .keepVoice)
        }
        try purgeAfterMonth(availableBytes: 10)
        XCTAssertTrue(retained.exists(for: saved.original))
        XCTAssertFalse(retained.exists(for: saved.added))
    }

    func test連補兩段_第一段補錄空白_只留那段() throws {
        let saved = try append("", to: spoken("原本的。"))
        let stored = try XCTUnwrap(store.load(id: saved.original))
        let second = try append("第二段。", to: stored)
        try purgeAfterMonth()
        XCTAssertTrue(retained.exists(for: saved.added))
        XCTAssertFalse(retained.exists(for: second.original))
        XCTAssertFalse(retained.exists(for: second.added))
    }

    func test空白那段_原篇進垃圾桶照舊清_真的刪了不留孤兒() throws {
        let saved = try append("", to: spoken(""))
        try purgeAfterMonth()
        XCTAssertTrue(retained.exists(for: saved.added))
        try store.moveToTrash(id: saved.original)
        try purgeAfterMonth()
        XCTAssertTrue(retained.exists(for: saved.original), "放回來時錄音要還在")
        XCTAssertFalse(retained.exists(for: saved.added))
        XCTAssertTrue(try store.deleteFromTrash(id: saved.original))
        try purgeAfterMonth()
        XCTAssertFalse(retained.exists(for: saved.original))
    }

    func test一直留著時不清_原篇真的刪了才清() throws {
        let saved = try append("", to: spoken("原本的。"))
        try purgeAfterMonth(keepsForever: true)
        XCTAssertTrue(retained.exists(for: saved.original))
        XCTAssertTrue(retained.exists(for: saved.added))
        try store.delete(id: saved.original)
        try purgeAfterMonth(keepsForever: true)
        XCTAssertFalse(retained.exists(for: saved.original))
        XCTAssertFalse(retained.exists(for: saved.added))
    }

    func test流水存檔前換成最新的_記的字數不會掉() throws {
        let original = spoken("")
        let saved = try append("補的。", to: original)
        var held = original
        try held.keepUserFields(from: XCTUnwrap(store.load(id: saved.original)))
        XCTAssertEqual(held.ownRecordingCharacters, 0)
        XCTAssertEqual(held.mergedRecordings?.map(\.characters), [3])
    }

    // MARK: - 舊存檔

    func test舊存檔補錄過_讀得到_看不出哪段空白就都留() throws {
        let saved = try writeOldArchive(draft: nil)
        let stored = try XCTUnwrap(store.load(id: saved.original))
        XCTAssertEqual(stored.mergedRecordings?.map(\.id), [saved.added])
        XCTAssertNil(stored.ownRecordingCharacters)
        try purgeAfterMonth()
        XCTAssertTrue(retained.exists(for: saved.original))
        XCTAssertTrue(retained.exists(for: saved.added))
    }

    func test舊存檔補錄過_有文字稿的照舊清() throws {
        let saved = try writeOldArchive(draft: "文字稿。")
        try purgeAfterMonth()
        XCTAssertFalse(retained.exists(for: saved.original))
        XCTAssertFalse(retained.exists(for: saved.added))
    }
}

// MARK: - 工具

private extension BlankRecordingPurgeTests {
    struct SavedPair {
        let original: UUID
        let added: UUID
    }

    func spoken(_ text: String) -> Transcript {
        Transcript(durationSeconds: 60, rawText: text)
    }

    func polished(_ text: String) -> Transcript {
        var transcript = spoken(text)
        transcript.applyPolish("稿。", model: "m", style: .keepVoice)
        return transcript
    }

    /// 走真的接著錄那條路，接好存檔，兩段錄音都放好。
    func append(_ text: String, to original: Transcript) throws -> SavedPair {
        var target = original
        let added = spoken(text)
        _ = TranscriptionQueue.append(added, to: &target, at: nil)
        try store.save(target)
        let pair = SavedPair(original: target.id, added: added.id)
        try putRecordings(pair)
        return pair
    }

    /// 這一版以前存的：補錄過，但沒有記轉出幾個字的那兩欄。
    func writeOldArchive(draft: String?) throws -> SavedPair {
        let pair = SavedPair(original: UUID(), added: UUID())
        let date = "2026-12-20T00:00:00Z"
        var json: [String: Any] = [
            "id": pair.original.uuidString,
            "createdAt": date,
            "durationSeconds": 90,
            "rawText": "接好的口語稿。",
            "combinedAt": date,
            "updatedAt": date,
            "mergedRecordings": [["id": pair.added.uuidString, "mergedAt": date]],
        ]
        json["draftText"] = draft
        try JSONSerialization.data(withJSONObject: json)
            .write(to: store.fileURL(for: pair.original))
        try putRecordings(pair)
        return pair
    }

    func putRecordings(_ pair: SavedPair) throws {
        for id in [pair.original, pair.added] {
            try Data(repeating: 0, count: 44).write(to: retained.url(for: id))
        }
    }

    /// 現在按「先不要」，一個月後清。
    func purgeAfterMonth(
        availableBytes: Int64 = 50_000_000_000,
        keepsForever: Bool = false
    ) throws {
        try retained.purge(
            loaded: store.loadAll(),
            excluding: [],
            keepsForever: keepsForever,
            declinedAt: Date(),
            now: Date().addingTimeInterval(30 * 24 * 60 * 60),
            availableBytes: availableBytes
        )
    }
}
