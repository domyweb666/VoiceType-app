@testable import MiSay
import XCTest

/// 2026-12-20 重新轉錄沒做完再按一次：換過設定的字要重轉，做好的塊不重送；轉出空白、接過補錄的不蓋稿。
/// 只准在模擬器跑：會存假金鑰、寫進歷史與留存錄音資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class RetranscribeAgainTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let suiteName = "RetranscribeAgainTests"
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-再按用")
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        savedIDs = []
    }

    override func tearDown() async throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            let recording = try RetainedRecordings().url(for: id)
            let progress = RecordingTranscriptionJob.progressURL(for: recording)
            try? FileManager.default.removeItem(at: recording)
            try? FileManager.default.removeItem(at: progress)
            try? store.delete(id: id)
        }
    }

    // MARK: - 不蓋稿

    func test只有口語稿的篇轉出空白_舊口語稿不動_進度檔清掉() async throws {
        let raw = try saved(Transcript(durationSeconds: 60, rawText: "好好的口語稿。"))
        let before = try bytes(of: raw)
        FakeOpenAIServer.reply = .http(status: 200, body: spoken(" "))

        let outcome = try await makeQueue().retranscribe(raw)

        XCTAssertEqual(outcome, .recordingUnreadable)
        XCTAssertEqual(try bytes(of: raw), before)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "空的不送整理")
        let progress = try RecordingTranscriptionJob.progressURL(for: recording(of: raw))
        XCTAssertFalse(FileManager.default.fileExists(atPath: progress.path), "下次真的重轉")
    }

    func test同意頁開著時接過補錄_手上是舊的也不重轉_講清楚() async throws {
        for draft in [nil, "改好的稿。"] {
            let held = try saved(
                Transcript(durationSeconds: 60, rawText: "第一段。", draftText: draft)
            )
            var merged = held
            let added = Transcript(durationSeconds: 30, rawText: "補錄。")
            _ = TranscriptionQueue.append(added, to: &merged, at: nil)
            try store.save(merged)
            let before = try bytes(of: held)

            let queue = try makeQueue()
            let outcome = await queue.retranscribe(held)

            XCTAssertEqual(outcome, .alreadyCombined)
            XCTAssertEqual(try bytes(of: held), before)
            XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
            XCTAssertTrue(queue.inFlight.isEmpty)
            XCTAssertFalse(queue.settings.isCoveredByAIConsent(held.id))
        }
        XCTAssertEqual(
            TranscriptDetailView.retranscribeFailure(.alreadyCombined),
            TranscriptDetailView.retranscribeCombinedNote
        )
    }

    // MARK: - 換了設定

    func test整理失敗後加了詞彙_上次的字作廢重轉() async throws {
        let old = try savedOld()
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: spoken("聽錯的。"))]
        FakeOpenAIServer.reply = .http(status: 401, body: "")
        _ = try await makeQueue().retranscribe(old)

        FakeOpenAIServer.reset()
        FakeOpenAIServer.queuedReplies = [
            .http(status: 200, body: spoken("聽對的。")),
            .http(status: 200, body: chat("新稿。")),
        ]
        let queue = try makeQueue()
        queue.settings.vocabulary = ["新詞"]
        guard case .finished = await queue.retranscribe(old) else {
            return XCTFail("應該換好")
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2, "重轉一次、整理一次")
        let stored = try XCTUnwrap(store.load(id: old.id))
        XCTAssertEqual(stored.rawText, "聽對的。")
        XCTAssertEqual(stored.draftText, "新稿。")
    }

    func test舊版留下的進度檔沒記用什麼轉_照舊沿用不重轉() async throws {
        let old = try savedOld()
        FakeOpenAIServer.reply = .http(status: 200, body: spoken("上次轉好的。"))
        // 一般的轉錄不記這一欄，留下的檔跟舊版一樣。
        let job = makeJob()
        _ = try await job.transcribe(recordingAt: recording(of: old))
        XCTAssertNil(try job.loadProgress(for: recording(of: old)).transcribedWith)

        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: chat("新稿。"))
        let queue = try makeQueue()
        queue.settings.vocabulary = ["新詞"]
        guard case .finished = await queue.retranscribe(old) else {
            return XCTFail("應該換好")
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "只有整理")
        XCTAssertEqual(try store.load(id: old.id)?.rawText, "上次轉好的。")
    }

    func test待轉錄續轉與錄音中先轉的_加了詞彙也不重送() async throws {
        let old = try savedOld(minutes: 12)
        let url = try recording(of: old)
        FakeOpenAIServer.reply = .http(status: 200, body: spoken("先。"))
        await makeJob().transcribeFinishedSegments(ofLive: url, progressAt: url)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)

        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: spoken("後。"))
        let text = try await makeJob(vocabulary: ["新詞"]).transcribe(recordingAt: url)
        XCTAssertEqual(text, "先。先。後。")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)
    }

    func test用什麼轉的_引擎不同就不同_詞彙只看送得出去的() {
        let plain = makeJob().transcriptionKey
        XCTAssertNotEqual(plain, makeJob(vocabulary: ["甲"]).transcriptionKey)
        XCTAssertEqual(
            makeJob(vocabulary: ["甲", "乙"]).transcriptionKey,
            makeJob(vocabulary: ["乙", "甲"]).transcriptionKey
        )
        XCTAssertFalse(makeJob(vocabulary: ["甲"]).transcriptionKey.contains("甲"))
        let onDevice = makeJob(engine: .appleOnDevice).transcriptionKey
        XCTAssertNotEqual(plain, onDevice)
        XCTAssertEqual(
            onDevice,
            makeJob(vocabulary: ["甲"], engine: .appleOnDevice).transcriptionKey
        )

        var progress = RecordingTranscriptionJob.Progress()
        progress.keepTexts(madeWith: plain)
        progress.segmentTexts = [0: "字"]
        progress.suspectSegments = [0]
        progress.keepTexts(madeWith: plain)
        XCTAssertEqual(progress.segmentTexts, [0: "字"])
        progress.keepTexts(madeWith: onDevice)
        XCTAssertEqual(progress.segmentTexts, [:])
        XCTAssertEqual(progress.suspectSegments, [])
        XCTAssertEqual(progress.transcribedWith, onDevice)
    }

    // MARK: - 做好的塊

    func test第二塊整理失敗_再按只送第二塊_換了潤飾方式就從頭送() async throws {
        let long = String(repeating: String(repeating: "字", count: 999) + "。", count: 3)
        for changesStyle in [false, true] {
            let old = try savedOld()
            let before = try bytes(of: old)
            FakeOpenAIServer.reset()
            FakeOpenAIServer.queuedReplies = [
                .http(status: 200, body: spoken(long)),
                .http(status: 200, body: chat("甲。")),
            ]
            FakeOpenAIServer.reply = .http(status: 401, body: "")
            let queue = try makeQueue()
            queue.settings.polishStyle = .keepVoice
            guard case .polishFailed = await queue.retranscribe(old) else {
                return XCTFail("第二塊應該失敗")
            }
            XCTAssertEqual(FakeOpenAIServer.requestCount, 3)
            XCTAssertEqual(try bytes(of: old), before, "做好的塊不准先寫進存檔")

            FakeOpenAIServer.reset()
            FakeOpenAIServer.reply = .http(status: 200, body: chat("乙。"))
            if changesStyle {
                queue.settings.polishStyle = .heavy
            }
            guard case .finished = await queue.retranscribe(old) else {
                return XCTFail("應該換好")
            }
            XCTAssertEqual(FakeOpenAIServer.requestCount, changesStyle ? 2 : 1)
            let stored = try XCTUnwrap(store.load(id: old.id))
            XCTAssertEqual(stored.rawText, long)
            XCTAssertEqual(stored.draftText, changesStyle ? "乙。\n\n乙。" : "甲。\n\n乙。")
        }
    }
}

// MARK: - 工具

private extension RetranscribeAgainTests {
    /// 有標題，整理完不會再多送一次取標題。
    func savedOld(minutes: Int = 1) throws -> Transcript {
        var old = Transcript(durationSeconds: 60, rawText: "舊口語。")
        old.applyPolish("舊稿。", model: "m", style: .keepVoice)
        old.title = "舊標題"
        return try saved(old, minutes: minutes)
    }

    /// 錄音是靜音：不到五分半整筆只送一次轉錄。
    func saved(_ transcript: Transcript, minutes: Int = 1) throws -> Transcript {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        var writer = try WAVFileWriter(creatingAt: recording(of: transcript))
        for _ in 0 ..< minutes {
            try writer.append(pcm: Data(repeating: 0, count: 60 * 32000))
        }
        try writer.finish()
        return transcript
    }

    func recording(of transcript: Transcript) throws -> URL {
        try RetainedRecordings().url(for: transcript.id)
    }

    func bytes(of transcript: Transcript) throws -> Data {
        try Data(contentsOf: store.fileURL(for: transcript.id))
    }

    func spoken(_ text: String) -> String {
        #"{"text":""# + text + #""}"#
    }

    func chat(_ content: String) -> String {
        #"{"content":[{"type":"text","text":""# + content
            + #""}],"stop_reason":"end_turn"}"#
    }

    func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        return URLSession(configuration: configuration)
    }

    func makeTranscriber() -> Transcriber {
        Transcriber(client: OpenAIClient(session: makeSession()), retryBaseDelaySeconds: 0.01)
    }

    func makeJob(
        vocabulary: [String] = [],
        engine: TranscriptionEngine = .openAI
    ) -> RecordingTranscriptionJob {
        RecordingTranscriptionJob(
            transcriber: makeTranscriber(),
            vocabulary: vocabulary,
            engine: engine
        )
    }

    /// 同一個測試裡叫兩次，設定沿用同一份，等於重新開 App。
    func makeQueue() throws -> TranscriptionQueue {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.transcriptionEngine = .openAI
        let client = ClaudeClient(session: makeSession())
        return TranscriptionQueue(
            transcriber: makeTranscriber(),
            polisher: Polisher(client: client, retryBaseDelaySeconds: 0.01, route: { .ownKey }),
            settings: settings
        )
    }
}
