@testable import MiSay
import XCTest

/// 2026-12-25 錄完先問要不要留：沒按「留下」之前什麼都不送；丟掉、復原、到期；先放著的補錄接回原位。
/// 只准在模擬器跑：會存假金鑰、寫進歷史與待轉錄資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class RecordingDecisionTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let decisions = RecordingDecisions()
    private let suiteName = "RecordingDecisionTests"
    private let spoken = #"{"text":"補錄口語。"}"#
    private var savedIDs: [UUID] = []
    private var recordings: [URL] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-先挑用")
        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: spoken)
        UserDefaults().removePersistentDomain(forName: suiteName)
        savedIDs = []
        recordings = []
    }

    override func tearDown() async throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            let merged = (try? store.load(id: id))?.mergedRecordings ?? []
            for recordingID in [id] + merged.map(\.id) {
                try? FileManager.default.removeItem(at: RetainedRecordings().url(for: recordingID))
            }
            try? store.delete(id: id)
        }
        for url in recordings {
            try? PendingRecordings().deleteDropped(recordingAt: url)
        }
    }

    // MARK: - 沒按留下什麼都不送

    func test還沒決定_整理_續轉_錄音中_先轉給人看_都不送() async throws {
        // 要長到真的切得出段：不夠長的話錄音中那一輪本來就沒東西可送，漏了也看不出來。
        let recording = try makeRecording(seconds: 12 * 60)
        XCTAssertEqual(try WAVSegmenter.finishedSegments(ofLive: recording).count, 2)
        let queue = try makeQueue()
        try leaveOnly(recording, for: queue)

        let outcome = await queue.process(recordingAt: recording)
        let single = await queue.processOne(recordingAt: recording)
        await queue.processPending()
        await queue.runLiveRound(ofLive: recording, progressAt: recording)
        queue.startPreview(recordingAt: recording)

        XCTAssertEqual(outcome, .notKept)
        XCTAssertEqual(single, .notKept)
        XCTAssertEqual(queue.previews[recording.lastPathComponent], .waitsForKeep)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0, "選了 OpenAI 轉錄，留下前聲音也不准送")

        queue.settings.transcriptionEngine = .appleOnDevice
        await queue.runLiveRound(ofLive: recording, progressAt: recording)
        XCTAssertNotNil(
            try RecordingTranscriptionJob().loadProgress(for: recording).segments,
            "這一輪真的切了段、試著在手機上轉"
        )
        queue.startPreview(recordingAt: recording)
        await queue.waitForPreview(ofRecordingNamed: recording.lastPathComponent)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0, "手機轉不出來也不准改送出去")
        XCTAssertTrue(FileManager.default.fileExists(atPath: recording.path))
    }

    func test記號壞掉_少日期_讀不到_都當還沒決定() async throws {
        let recording = try makeRecording()
        let file = RecordingDecisions.fileURL(next: recording)
        for broken in ["", "不是 JSON", #"{"choice":"kep"}"#, #"{"choice":"dropped"}"#] {
            try Data(broken.utf8).write(to: file)
            XCTAssertEqual(decisions.choice(forRecordingAt: recording), .undecided)
        }
        try decisions.save(.kept, forRecordingAt: recording)
        try setPermissions(0, of: file)
        defer { try? setPermissions(0o600, of: file) }
        let outcome = try await makeQueue().process(recordingAt: recording)
        XCTAssertEqual(outcome, .notKept)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    func test收進待轉錄_同名的舊記號不沿用() throws {
        let name = "rec-\(UUID().uuidString).wav"
        let destination = try PendingRecordings().directoryURL().appending(path: name)
        try Data(#"{"choice":"kept"}"#.utf8)
            .write(to: RecordingDecisions.fileURL(next: destination))
        let source = FileManager.default.temporaryDirectory.appending(path: name)
        try writeSilence(to: source)
        try recordings.append(PendingRecordings().accept(recordingAt: source))
        XCTAssertEqual(decisions.choice(forRecordingAt: destination), .undecided)
    }

    func test留下_連按兩次_只送一次() async throws {
        let recording = try makeRecording()
        let queue = try makeQueue()
        AppSettings.shared.declineAIConsent()
        try queue.keep(recordingAt: recording)
        try queue.keep(recordingAt: recording)
        let first = Task { await queue.process(recordingAt: recording) }
        let second = Task { await queue.process(recordingAt: recording) }
        let outcomes = await [first.value, second.value]
        for case let .awaitingConsent(kept) in outcomes.compactMap(\.self) {
            savedIDs.append(kept.id)
        }
        XCTAssertEqual(savedIDs.count, 1)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "不同意潤飾，只有轉錄那一次")
        XCTAssertEqual(decisions.choice(forRecordingAt: recording), .undecided, "記號跟著清掉")
    }

    // MARK: - 丟掉、復原、到期

    func test丟掉再復原_回到還沒決定_錄音還在() throws {
        let recording = try makeRecording()
        let queue = try makeQueue()
        try queue.drop(recordingAt: recording)
        let dropped = try PendingRecordings().shelves()
        XCTAssertTrue(dropped.dropped.contains { $0.id == recording.lastPathComponent })
        XCTAssertFalse(dropped.undecided.contains { $0.id == recording.lastPathComponent })
        XCTAssertThrowsError(try queue.keep(recordingAt: recording), "丟掉的要先放回來")

        try queue.restoreDropped(recordingAt: recording)
        let restored = try PendingRecordings().shelves()
        XCTAssertTrue(restored.undecided.contains { $0.id == recording.lastPathComponent })
        XCTAssertTrue(FileManager.default.fileExists(atPath: recording.path))
    }

    func test留下的不能丟() throws {
        let recording = try makeRecording()
        let queue = try makeQueue()
        try queue.keep(recordingAt: recording)
        XCTAssertThrowsError(try queue.drop(recordingAt: recording))
        XCTAssertEqual(decisions.choice(forRecordingAt: recording), .kept)
    }

    func test丟掉滿三十天_錄音跟字一起清_沒滿的和沒決定的留著() async throws {
        let now = Date()
        let old = try makeRecording()
        let recent = try makeRecording()
        let undecided = try makeRecording()
        var progress = RecordingTranscriptionJob.Progress()
        progress.segmentTexts[0] = "轉好的字"
        try RecordingTranscriptionJob().saveProgress(progress, for: old)
        try RecordingMarks().add(3, forRecordingNamed: old.lastPathComponent)
        let queue = try makeQueue()
        queue.rememberAppendTarget(
            .init(transcriptID: UUID(), insertion: nil),
            forRecordingNamed: old.lastPathComponent
        )
        try queue.drop(recordingAt: old, now: now.addingTimeInterval(-30 * 24 * 60 * 60))
        try queue.drop(recordingAt: recent, now: now.addingTimeInterval(-29 * 24 * 60 * 60))

        await queue.deleteExpiredDropped(now: now)

        let prefix = old.deletingPathExtension().lastPathComponent
        let left = try FileManager.default
            .contentsOfDirectory(atPath: PendingRecordings().directoryURL().path)
            .filter { $0.hasPrefix(prefix) }
        XCTAssertEqual(left, [], "字、重點、接回哪裡、記號都不留")
        XCTAssertTrue(FileManager.default.fileExists(atPath: recent.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: undecided.path))
    }

    // MARK: - 接著錄

    func test接著錄先放著_重開後才留下_接回同一篇同一位置() async throws {
        AppSettings.shared.declineAIConsent()
        let draft = "第一段。\n\n第二段。"
        let target = Transcript(durationSeconds: 60, rawText: "原", draftText: draft)
        try store.save(target)
        savedIDs.append(target.id)
        let recording = try makeRecording()
        try makeQueue().rememberAppendTarget(
            .init(transcriptID: target.id, insertion: InsertionPoint(offset: 4, in: draft)),
            forRecordingNamed: recording.lastPathComponent
        )

        // 重新開 App：流水是新的，只剩磁碟上的。
        let reopened = try makeQueue()
        XCTAssertTrue(reopened.hasUnfinishedAppend(to: target.id), "空白的原篇不能先被收掉")
        XCTAssertFalse(reopened.hasKeptAppend(to: target.id))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)

        try reopened.keep(recordingAt: recording)
        _ = await reopened.process(recordingAt: recording)
        let merged = try XCTUnwrap(store.load(id: target.id))
        XCTAssertEqual(merged.draftText, "第一段。\n\n補錄口語。\n\n第二段。")
        XCTAssertFalse(reopened.hasUnfinishedAppend(to: target.id))
    }

    // MARK: - 畫面的字

    func test畫面的字() {
        XCTAssertEqual(
            RecordingDecisionView.subtitle(seconds: 137),
            "錄了 2 分 17 秒，還沒送給 AI。"
        )
        XCTAssertEqual(
            RecordingSheetView.droppedText(seconds: 137),
            "已丟掉剛剛那段 2 分 17 秒"
        )
        XCTAssertEqual(
            UndecidedListView.rowText("今天早上散步。後來下雨了。", state: .done),
            "今天早上散步"
        )
        XCTAssertEqual(TranscriptListView.trashTitle(count: 3), "垃圾桶（3 篇）")
        XCTAssertEqual(
            TranscriptListView.trashTitle(count: 3, recordings: 1),
            "垃圾桶（3 篇、錄音 1 段）"
        )
    }
}

// MARK: - 工具

private extension RecordingDecisionTests {
    /// 設定選 OpenAI 轉錄：最容易漏送的那一種。
    func makeQueue() throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let session = URLSession(configuration: configuration)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.transcriptionEngine = .openAI
        // 別的測試留下的舊篇不續做。
        settings.grantAIConsent()
        return TranscriptionQueue(
            transcriber: Transcriber(
                client: OpenAIClient(session: session),
                retryBaseDelaySeconds: 0.01
            ),
            polisher: Polisher(
                client: ClaudeClient(session: session),
                retryBaseDelaySeconds: 0.01,
                route: { .ownKey }
            ),
            settings: settings
        )
    }

    /// 別的測試留下的錄音不送，只看這一筆。
    func leaveOnly(_ recording: URL, for queue: TranscriptionQueue) throws {
        let others = try PendingRecordings().list().map(\.id)
        queue.refusedRecordings = Set(others).subtracting([recording.lastPathComponent])
    }

    func makeRecording(seconds: Int = 60) throws -> URL {
        let url = try PendingRecordings().directoryURL()
            .appending(path: "rec-\(UUID().uuidString).wav")
        recordings.append(url)
        try writeSilence(to: url, seconds: seconds)
        return url
    }

    /// 預設一分鐘的靜音：不到一段。
    func writeSilence(to url: URL, seconds: Int = 60) throws {
        var writer = try WAVFileWriter(creatingAt: url)
        try writer.append(pcm: Data(repeating: 0, count: seconds * 32000))
        try writer.finish()
    }

    func setPermissions(_ mode: Int, of file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
    }
}
