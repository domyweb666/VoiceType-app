@testable import MiSay
import XCTest

/// 2026-12-21 只有口語稿的錄音什麼時候清：真的放檔、真的跑清理，看檔案還在不在。
/// 錄音放暫存資料夾；文字稿走真的存檔，所以只准在模擬器跑：會清掉文字稿資料夾。
final class RawOnlyPurgeTests: XCTestCase {
    private let store = TranscriptStore()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60
    private let lowSpace: Int64 = 900_000_000
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "RawOnlyPurgeTests-\(UUID().uuidString)", directoryHint: .isDirectory)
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

    // MARK: - 只有口語稿

    func test不同意滿七天清_差一秒不清() throws {
        let raw = try savedRaw(daysAgo: 30)
        try purge(declinedAt: daysAgo(7).addingTimeInterval(1))
        XCTAssertTrue(retained.exists(for: raw.id))
        try purge(declinedAt: daysAgo(7))
        XCTAssertFalse(retained.exists(for: raw.id))
        XCTAssertEqual(try store.load(id: raw.id)?.rawText, "口語稿。", "只清錄音，字不動")
    }

    func test不同意很久了_從口語稿存好起算七天() throws {
        let almost = try savedRaw(at: daysAgo(7).addingTimeInterval(1))
        let due = try savedRaw(daysAgo: 7)
        try purge(declinedAt: daysAgo(100))
        XCTAssertTrue(retained.exists(for: almost.id))
        XCTAssertFalse(retained.exists(for: due.id))
    }

    func test剛按先不要_以前的舊錄音不清() throws {
        let raw = try savedRaw(daysAgo: 300)
        try purge(declinedAt: now)
        try purge(declinedAt: daysAgo(6))
        XCTAssertTrue(retained.exists(for: raw.id))
    }

    /// 還沒問、同意了但沒整理成功，清理拿到的都是沒有不同意時間。
    func test沒有不同意_放再久都不清_空間不夠也不清() throws {
        let raw = try savedRaw(daysAgo: 300)
        try purge(declinedAt: nil)
        try purge(declinedAt: nil, availableBytes: lowSpace)
        XCTAssertTrue(retained.exists(for: raw.id))
    }

    func test空間不夠_只有口語稿的不提早清_整理好的照舊提早清() throws {
        let raw = try savedRaw(daysAgo: 30)
        let polished = try savedPolished(daysAgo: 0)
        try purge(declinedAt: daysAgo(6), availableBytes: lowSpace)
        XCTAssertTrue(retained.exists(for: raw.id))
        XCTAssertFalse(retained.exists(for: polished.id))
    }

    func test一直留著_全部不清() throws {
        let added = UUID()
        let raw = try savedRaw(daysAgo: 30, merging: [(added, 30)])
        let polished = try savedPolished(daysAgo: 30)
        try purge(declinedAt: daysAgo(30), availableBytes: lowSpace, keepsForever: true)
        for id in [raw.id, added, polished.id] {
            XCTAssertTrue(retained.exists(for: id))
        }
    }

    func test口語稿空白_不清() throws {
        let blank = try savedRaw(daysAgo: 30, text: " \n ")
        try purge(declinedAt: daysAgo(30))
        XCTAssertTrue(retained.exists(for: blank.id))
    }

    func test存檔讀不到的那篇_不清() throws {
        let raw = try savedRaw(daysAgo: 30)
        try Data("這不是文字稿檔".utf8).write(to: store.fileURL(for: raw.id))
        try purge(declinedAt: daysAgo(30))
        XCTAssertTrue(retained.exists(for: raw.id))
    }

    func test正在用的不清_原篇正在整理時補錄的也不清() throws {
        let added = UUID()
        let raw = try savedRaw(daysAgo: 30, merging: [(added, 30)])
        try purge(declinedAt: daysAgo(30), busy: [raw.id.uuidString])
        XCTAssertTrue(retained.exists(for: raw.id))
        XCTAssertTrue(retained.exists(for: added))
    }

    func test手機時間往回調_不清() throws {
        let raw = try savedRaw(at: now.addingTimeInterval(30 * day))
        try purge(declinedAt: daysAgo(30))
        let old = try savedRaw(daysAgo: 30)
        try purge(declinedAt: now.addingTimeInterval(30 * day))
        XCTAssertTrue(retained.exists(for: raw.id))
        XCTAssertTrue(retained.exists(for: old.id))
    }

    // MARK: - 補錄

    func test原篇只有口語稿_補錄的跟著原篇() throws {
        let added = UUID()
        let raw = try savedRaw(daysAgo: 30, merging: [(added, 30)])
        try purge(declinedAt: nil, availableBytes: lowSpace)
        try purge(declinedAt: daysAgo(6), availableBytes: lowSpace)
        XCTAssertTrue(retained.exists(for: added), "沒不同意、不同意沒滿七天都不清")
        try purge(declinedAt: daysAgo(7))
        XCTAssertFalse(retained.exists(for: added))
        XCTAssertFalse(retained.exists(for: raw.id))
    }

    func test原篇有文字稿_補錄的照舊七天_空間不夠提早清() throws {
        let fresh = UUID()
        let old = UUID()
        _ = try savedPolished(daysAgo: 30, merging: [(fresh, 6), (old, 7)])
        try purge(declinedAt: nil)
        XCTAssertTrue(retained.exists(for: fresh))
        XCTAssertFalse(retained.exists(for: old))
        try purge(declinedAt: nil, availableBytes: lowSpace)
        XCTAssertFalse(retained.exists(for: fresh))
    }

    func test放很久的原篇剛整理好_補錄的不馬上清() throws {
        let added = UUID()
        _ = try savedPolished(daysAgo: 6, merging: [(added, 30)])
        try purge(declinedAt: nil)
        XCTAssertTrue(retained.exists(for: added))
    }

    func test原篇在垃圾桶照舊_真的刪了就不留孤兒() throws {
        let fresh = UUID()
        let old = UUID()
        let raw = try savedRaw(daysAgo: 30, merging: [(fresh, 6), (old, 7)])
        try store.moveToTrash(id: raw.id, now: now)
        try purge(declinedAt: nil)
        XCTAssertTrue(retained.exists(for: raw.id), "放回來時錄音要還在")
        XCTAssertTrue(retained.exists(for: fresh))
        XCTAssertFalse(retained.exists(for: old))

        XCTAssertTrue(try store.deleteFromTrash(id: raw.id))
        try purge(declinedAt: nil)
        XCTAssertFalse(retained.exists(for: raw.id))
        XCTAssertFalse(retained.exists(for: fresh))
    }

    func test原篇讀不到_補錄的不清() throws {
        let added = UUID()
        let raw = try savedRaw(daysAgo: 30, merging: [(added, 30)])
        try Data("這不是文字稿檔".utf8).write(to: store.fileURL(for: raw.id))
        try purge(declinedAt: daysAgo(30), availableBytes: lowSpace)
        XCTAssertTrue(retained.exists(for: added))
    }
}

// MARK: - 工具

private extension RawOnlyPurgeTests {
    func daysAgo(_ days: Double) -> Date {
        now.addingTimeInterval(-days * day)
    }

    func savedRaw(
        daysAgo days: Double,
        text: String = "口語稿。",
        merging added: [(id: UUID, daysAgo: Double)] = []
    ) throws -> Transcript {
        try savedRaw(at: daysAgo(days), text: text, merging: added)
    }

    func savedRaw(
        at date: Date,
        text: String = "口語稿。",
        merging added: [(id: UUID, daysAgo: Double)] = []
    ) throws -> Transcript {
        let raw = Transcript(createdAt: date, durationSeconds: 60, rawText: text, updatedAt: date)
        return try saved(raw, merging: added)
    }

    func savedPolished(
        daysAgo days: Double,
        merging added: [(id: UUID, daysAgo: Double)] = []
    ) throws -> Transcript {
        let polished = Transcript(
            createdAt: daysAgo(60),
            durationSeconds: 60,
            rawText: "口語稿。",
            draftText: "文字稿。",
            polishedAt: daysAgo(days),
            updatedAt: daysAgo(days)
        )
        return try saved(polished, merging: added)
    }

    /// 存進文字稿，自己和補錄的錄音檔都放好。
    func saved(
        _ transcript: Transcript,
        merging added: [(id: UUID, daysAgo: Double)]
    ) throws -> Transcript {
        var stored = transcript
        if !added.isEmpty {
            stored.mergedRecordings = added.map {
                MergedRecording(id: $0.id, mergedAt: daysAgo($0.daysAgo), characters: 3)
            }
            stored.ownRecordingCharacters = 3
            stored.combinedAt = stored.updatedAt
        }
        try store.save(stored)
        for id in [stored.id] + added.map(\.id) {
            try Data(repeating: 0, count: 44).write(to: retained.url(for: id))
        }
        return stored
    }

    func purge(
        declinedAt: Date?,
        availableBytes: Int64? = 50_000_000_000,
        keepsForever: Bool = false,
        busy: Set<String> = []
    ) throws {
        try retained.purge(
            loaded: store.loadAll(),
            excluding: busy,
            keepsForever: keepsForever,
            declinedAt: declinedAt,
            now: now,
            availableBytes: availableBytes
        )
    }
}
