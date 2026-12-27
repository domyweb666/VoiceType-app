@testable import MiSay
import XCTest

/// 錄完先問要不要留，碰上走芋音伺服器（2026-12-27 合併）：沒按「留下」之前，伺服器一個請求都收不到；
/// 伺服器整理回來的長段，手機一樣補切。
/// 只准在模擬器跑：會改同意設定、寫進歷史與待轉錄資料夾；每條自己清掉。
@MainActor
final class KeepFirstServerTests: XCTestCase {
    private let store = TranscriptStore()
    private let suiteName = "KeepFirstServerTests"
    private let long = String(repeating: "這是一句大概二十個字左右的話喔。", count: 10)
    private var savedIDs: [UUID] = []
    private var recordings: [URL] = []

    override func setUp() async throws {
        YuyinFixture.setUp()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        FakeYuyinServer.reply("/v1/status", .http(status: 500, body: ""))
        FakeYuyinServer.reply("/v1/title", .http(status: 200, body: #"{"ok":true,"title":"標題"}"#))
        savedIDs = []
        recordings = []
    }

    override func tearDown() async throws {
        YuyinFixture.tearDown()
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

    // MARK: - 沒按留下什麼都不送

    /// 字已經在手機上轉好了：只要漏過「留下」那一關，下一步就是送伺服器。
    func test還沒決定_丟掉_都不送伺服器_留下才送() async throws {
        let recording = try makeTranscribedRecording()
        let queue = try makeQueue()
        let others = try PendingRecordings().list().map(\.id)
        queue.refusedRecordings = Set(others).subtracting([recording.lastPathComponent])
        FakeYuyinServer.reply("/v1/tidy", done("好了。"))

        for isDropped in [false, true] {
            if isDropped {
                try queue.drop(recordingAt: recording)
            }
            let outcome = await queue.process(recordingAt: recording)
            let single = await queue.processOne(recordingAt: recording)
            await queue.processPending()
            queue.startPreview(recordingAt: recording)
            await queue.waitForPreview(ofRecordingNamed: recording.lastPathComponent)
            XCTAssertEqual(outcome, .notKept)
            XCTAssertEqual(single, .notKept)
            XCTAssertEqual(FakeYuyinServer.receivedCount, 0, "丟掉了：\(isDropped)")
        }

        try queue.restoreDropped(recordingAt: recording)
        try queue.keep(recordingAt: recording)
        guard case let .finished(finished) = await queue.process(recordingAt: recording) else {
            return XCTFail("留下之後應該整理得完")
        }
        XCTAssertEqual(finished.draftText, "好了。")
        XCTAssertEqual(tidied, ["手機轉好的字。"])
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    func test錄音中_轉好的字夠整理一塊_也不送伺服器() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let live = directory.appending(path: "live.wav")
        // 12 分鐘才切得出錄完的段。
        try writeSilence(to: live, seconds: 12 * 60)
        let finalURL = directory.appending(path: "final.wav")
        let job = RecordingTranscriptionJob()
        var progress = RecordingTranscriptionJob.Progress()
        try progress.adopt(WAVSegmenter.finishedSegments(ofLive: live))
        progress.segmentTexts[0] = TidyRoundTests.sentences("甲乙丙")
        try job.saveProgress(progress, for: finalURL)

        try await makeQueue().runLiveRound(ofLive: live, progressAt: finalURL)

        XCTAssertEqual(FakeYuyinServer.receivedCount, 0)
        XCTAssertEqual(try job.loadProgress(for: finalURL).polishedDrafts, [])
    }

    // MARK: - 伺服器整理回來的也補切

    func test整篇新整理_長段補切過() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: "口語稿。"))
        FakeYuyinServer.reply("/v1/tidy", done(long))
        guard case let .finished(finished) = try await makeQueue().retryPolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertNotEqual(ParagraphRecut.recut(long), long, "這段要長到真的會切")
        XCTAssertEqual(finished.draftText, ParagraphRecut.recut(long))
    }

    func test再整理_長段補切過() async throws {
        var polished = Transcript(durationSeconds: 60, rawText: "口語稿。")
        polished.applyPolish("文字稿。", model: "m", style: .keepVoice)
        let transcript = try saved(polished)
        FakeYuyinServer.reply("/v1/tidy", done(long))
        guard case let .finished(finished) = try await makeQueue().repolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertEqual(finished.draftText, ParagraphRecut.recut(long))
    }

    func test整理到一半接著做_長段補切過() async throws {
        let raw = TidyRoundTests.sentences("甲乙丙")
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: raw))
        let extra = #","unit":"chars","need":1000,"left":0"#
        let quota = YuyinFixture.refusal("quota", extra: extra)
        FakeYuyinServer.reply("/v1/tidy", done("一"), .http(status: 402, body: quota))
        let queue = try makeQueue()
        guard case let .outOfAllowance(kept, _) = await queue.retryPolish(transcript) else {
            return XCTFail("應該是免費字數用完")
        }
        FakeYuyinServer.reply("/v1/tidy", done(long))
        guard case let .finished(finished) = await queue.polishOnRequest(kept) else {
            return XCTFail("應該接著整理完")
        }
        XCTAssertEqual(finished.draftText, "一\n\n" + ParagraphRecut.recut(long))
    }
}

// MARK: - 工具

private extension KeepFirstServerTests {
    var tidied: [String] {
        FakeYuyinServer.received("/v1/tidy").compactMap { $0.json["text"] as? String }
    }

    func done(_ text: String) -> FakeYuyinServer.Reply {
        .http(status: 200, body: #"{"ok":true,"text":"\#(text)"}"#)
    }

    func saved(_ transcript: Transcript) throws -> Transcript {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        return transcript
    }

    /// 轉錄也接假的：真的漏送時數得到，也不會連出去。
    func makeQueue() throws -> TranscriptionQueue {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.polishStyle = .keepVoice
        settings.transcriptionEngine = .appleOnDevice
        // 別的測試留下的舊篇不續做。
        settings.grantAIConsent()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = OpenAIClient(session: URLSession(configuration: configuration))
        return try TranscriptionQueue(
            transcriber: Transcriber(client: client, retryBaseDelaySeconds: 0.01),
            polisher: YuyinFixture.polisher(),
            settings: settings
        )
    }

    /// 一分鐘的靜音，字在手機上轉好了，還沒按留下。
    func makeTranscribedRecording() throws -> URL {
        let url = try PendingRecordings().directoryURL()
            .appending(path: "rec-\(UUID().uuidString).wav")
        recordings.append(url)
        try writeSilence(to: url, seconds: 60)
        var progress = RecordingTranscriptionJob.Progress()
        try progress.adopt(WAVSegmenter.plan(url))
        progress.segmentTexts[0] = "手機轉好的字。"
        try RecordingTranscriptionJob().saveProgress(progress, for: url)
        savedIDs.append(progress.transcriptID)
        return url
    }

    func writeSilence(to url: URL, seconds: Int) throws {
        var writer = try WAVFileWriter(creatingAt: url)
        try writer.append(pcm: Data(repeating: 0, count: seconds * 32000))
        try writer.finish()
    }
}
