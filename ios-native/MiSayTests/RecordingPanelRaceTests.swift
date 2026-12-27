@testable import MiSay
import XCTest

/// 2026-12-25 審查：面板開著不續轉、收起來補跑；等手機先轉的那一步取消得了、刪得乾淨；重播與接回去的字。
/// 只准在模擬器跑：會存假金鑰、寫進歷史與待轉錄資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class RecordingPanelRaceTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let suiteName = "RecordingPanelRaceTests"
    private var savedIDs: [UUID] = []
    private var recordings: [URL] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-面板用")
        AppSettings.shared.declineAIConsent()
        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: #"{"text":"口語。"}"#)
        UserDefaults().removePersistentDomain(forName: suiteName)
        savedIDs = []
        recordings = []
    }

    override func tearDown() async throws {
        try keyStore.delete()
        AppSettings.shared.resetAIConsent()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            try? FileManager.default.removeItem(at: RetainedRecordings().url(for: id))
            try? store.delete(id: id)
        }
        for url in recordings {
            try? PendingRecordings().deleteDropped(recordingAt: url)
        }
    }

    // MARK: - 面板與自動續轉

    func test面板開著_續轉與回到前景都不搶_收起來才補跑() async throws {
        let recording = try makeKeptRecording()
        let queue = try makeQueue(only: recording)
        let panel = UUID()
        queue.startPendingRun(isPanelOpening: true)
        queue.panelOpened(panel)
        queue.startPendingRun()
        queue.returnedToForeground()
        XCTAssertNil(queue.pendingRun)

        guard case let .awaitingConsent(kept) = await queue.process(recordingAt: recording) else {
            return XCTFail("面板自己要拿到結局，不能是 nil")
        }
        savedIDs.append(kept.id)
        XCTAssertNil(queue.pendingRun)

        queue.panelClosed(panel)
        XCTAssertNotNil(queue.pendingRun, "收起來補跑")
        await queue.pendingRun?.value
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "同一段不重送")
    }

    func test沒有人要續轉_面板收起來不多跑() throws {
        let queue = try makeQueue(only: makeKeptRecording())
        let panel = UUID()
        queue.panelOpened(panel)
        queue.panelClosed(panel)
        XCTAssertNil(queue.pendingRun)
    }

    // MARK: - 等手機先轉的那一步

    func test回到前景取消卡住的續轉_等著的先轉一起停_轉好的字留著() async throws {
        let recording = try makeKeptRecording()
        let name = recording.lastPathComponent
        let progress = try saveFinishedProgress(for: recording)
        savedIDs.append(progress.transcriptID)
        let queue = try makeQueue(only: recording)
        queue.previewTasks[name] = stuckPreview()
        queue.startPendingRun()
        try await waitUntil { queue.waitingForPreview.contains(name) }
        XCTAssertTrue(queue.waitingForPreview.contains(name))

        queue.lastBackgroundedAt = Date().addingTimeInterval(-60)
        queue.returnedToForeground()
        await queue.pendingRun?.value

        XCTAssertEqual(try store.load(id: progress.transcriptID)?.rawText, "手機轉好的字。")
        XCTAssertFalse(FileManager.default.fileExists(atPath: recording.path), "搬進留存區了")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0, "轉好的段不重轉")
    }

    func test刪掉待轉錄的_先等先轉的停下_不留孤兒進度檔() async throws {
        let recording = try makeKeptRecording()
        let name = recording.lastPathComponent
        let queue = try makeQueue(only: recording)
        // 停下來之前又寫了一次進度檔：刪在它前面就會留下孤兒。
        queue.previewTasks[name] = Task {
            await Self.waitUntilCancelled()
            _ = try? saveFinishedProgress(for: recording)
        }
        let waiting = Task { await queue.process(recordingAt: recording) }
        try await waitUntil { queue.waitingForPreview.contains(name) }

        try await queue.deletePending(PendingRecordings.recording(at: recording))
        let outcome = await waiting.value

        XCTAssertNil(outcome, "刪掉了就不往下整理")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
        let prefix = recording.deletingPathExtension().lastPathComponent
        let left = try FileManager.default
            .contentsOfDirectory(atPath: PendingRecordings().directoryURL().path)
            .filter { $0.hasPrefix(prefix) }
        XCTAssertEqual(left, [])
    }

    // MARK: - 畫面

    func test重播_同一段連續放不出來_每次都講得出來() {
        let player = RecordingPlayer()
        let missing = FileManager.default.temporaryDirectory.appending(path: "沒有這個檔.wav")
        XCTAssertFalse(player.toggle(missing))
        XCTAssertFalse(player.toggle(missing))
        XCTAssertFalse(player.isPlaying(missing))
    }

    func test沒送AI的那句_從錄音頁留下的補錄_講放回文稿() {
        XCTAssertEqual(
            RecordingResultView.keptRawMessage(isInEditor: false, isMerged: true, isWaiting: false),
            "這段已經放回文稿裡，沒有送給 AI 整理。"
        )
        XCTAssertEqual(
            RecordingResultView.keptRawMessage(
                isInEditor: false,
                isMerged: false,
                isWaiting: false
            ),
            "這是剛轉好的口語稿，沒有送給 AI 整理。"
        )
    }
}

// MARK: - 工具

private extension RecordingPanelRaceTests {
    /// 別的測試留下的錄音不送，只看這一筆。
    func makeQueue(only recording: URL) throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let session = URLSession(configuration: configuration)
        let settings = try AppSettings(defaults: XCTUnwrap(UserDefaults(suiteName: suiteName)))
        settings.transcriptionEngine = .openAI
        let queue = TranscriptionQueue(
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
        let others = try PendingRecordings().list().map(\.id)
        queue.refusedRecordings = Set(others).subtracting([recording.lastPathComponent])
        return queue
    }

    /// 一分鐘的靜音，已經按了留下。
    func makeKeptRecording() throws -> URL {
        let url = try PendingRecordings().directoryURL()
            .appending(path: "rec-\(UUID().uuidString).wav")
        recordings.append(url)
        var writer = try WAVFileWriter(creatingAt: url)
        try writer.append(pcm: Data(repeating: 0, count: 60 * 32000))
        try writer.finish()
        try RecordingDecisions().save(.kept, forRecordingAt: url)
        return url
    }

    /// 整段都在手機上轉好了的進度檔。
    func saveFinishedProgress(
        for recording: URL
    ) throws -> RecordingTranscriptionJob.Progress {
        var progress = RecordingTranscriptionJob.Progress()
        try progress.adopt(WAVSegmenter.plan(recording))
        progress.segmentTexts[0] = "手機轉好的字。"
        try RecordingTranscriptionJob().saveProgress(progress, for: recording)
        return progress
    }

    /// 卡住的先轉：沒人取消就一直不結束。
    func stuckPreview() -> Task<Void, Never> {
        Task { await Self.waitUntilCancelled() }
    }

    static func waitUntilCancelled() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    /// 最多等十秒；等不到就往下走，讓後面的斷言講哪裡不對。
    func waitUntil(_ isDone: () -> Bool) async throws {
        for _ in 0 ..< 100 where !isDone() {
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
