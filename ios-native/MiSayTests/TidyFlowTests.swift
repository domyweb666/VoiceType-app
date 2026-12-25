@testable import MiSay
import XCTest

/// 走芋音伺服器的整理，碰到別的事的時候（2026-12-25）：一時的錯、補錄、垃圾桶、換路線、重轉。
/// 只准在模擬器跑：會存假金鑰、改同意設定、寫進歷史與留存錄音資料夾；每條自己清掉。
@MainActor
final class TidyFlowTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let suiteName = "TidyFlowTests"
    private let raw = TidyRoundTests.sentences("甲乙丙")
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        YuyinFixture.setUp()
        try keyStore.save("sk-test-假金鑰-整理流水用")
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        FakeYuyinServer.reply("/v1/status", .http(status: 500, body: ""))
        savedIDs = []
    }

    override func tearDown() async throws {
        YuyinFixture.tearDown()
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            let recording = try RetainedRecordings().url(for: id)
            let progress = RecordingTranscriptionJob.progressURL(for: recording)
            try? FileManager.default.removeItem(at: recording)
            try? FileManager.default.removeItem(at: progress)
            _ = try? store.deleteFromTrash(id: id)
            try? store.delete(id: id)
        }
    }

    // MARK: - 一時的錯

    func test錄音中伺服器一時忙_隔一陣子才再送_編號照舊() async throws {
        let job = RecordingTranscriptionJob()
        let recording = try liveRecording(job)
        defer { job.cleanUp(recordingAt: recording) }
        FakeYuyinServer.reply("/v1/tidy", refused("ai_down"))
        let queue = try makeQueue()
        await queue.polishFinishedChunks(job: job, progressAt: recording)
        await queue.polishFinishedChunks(job: job, progressAt: recording)
        XCTAssertEqual(tidied.count, ServerRetry.maxAttempts, "不是每 15 秒都再送")
        XCTAssertNil(try job.loadProgress(for: recording).tidyStoppedAt)

        queue.liveTidyResumesAt = .distantPast
        FakeYuyinServer.reply("/v1/tidy", done("一"))
        await queue.polishFinishedChunks(job: job, progressAt: recording)
        XCTAssertEqual(try job.loadProgress(for: recording).polishedDrafts, ["一"])
        XCTAssertEqual(Set(tidied.compactMap { $0["request_id"] as? String }).count, 1)
    }

    func test錄音中答案不能用_停到錄完() async throws {
        for code in ["cut_off", "bad_output", "refused", "too_many", "budget"] {
            let job = RecordingTranscriptionJob()
            let recording = try liveRecording(job)
            defer { job.cleanUp(recordingAt: recording) }
            FakeYuyinServer.reply("/v1/tidy", refused(code))
            let before = tidied.count
            let queue = try makeQueue()
            await queue.polishFinishedChunks(job: job, progressAt: recording)
            queue.liveTidyResumesAt = .distantPast
            await queue.polishFinishedChunks(job: job, progressAt: recording)
            XCTAssertEqual(tidied.count, before + 1, code)
            XCTAssertNotNil(try job.loadProgress(for: recording).tidyStoppedAt, code)
        }
    }

    func test停止後伺服器一時忙_可以自動接著做_點數只先問一次() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: "一小段。"))
        FakeYuyinServer.reply("/v1/status", .failure(.networkConnectionLost))
        FakeYuyinServer.reply("/v1/tidy", refused("ai_busy"))
        let queue = try makeQueue()
        guard case .polishFailed = await queue.retryPolish(transcript) else {
            return XCTFail("應該沒整理成")
        }
        XCTAssertEqual(FakeYuyinServer.received("/v1/status").count, 1)
        XCTAssertEqual(tidied.count, ServerRetry.maxAttempts)
        let kept = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertNil(kept.tidyRound?.stoppedAt)
        XCTAssertTrue(queue.canResumePolish(kept, since: .distantPast))
    }

    // MARK: - 補錄

    func test補錄併回只有口語稿的原篇_整篇只整理一次() async throws {
        let target = try saved(titled(Transcript(durationSeconds: 60, rawText: "原本的。")))
        let added = try saved(Transcript(durationSeconds: 30, rawText: "補的。"))
        FakeYuyinServer.reply("/v1/tidy", done("整篇好了"))
        let queue = try makeQueue()
        queue.appendTargetsByTranscript[added.id] = .init(transcriptID: target.id, insertion: nil)
        guard case let .finished(finished) = await queue.polishOrNotifyRaw(added) else {
            return XCTFail("應該整理完")
        }
        XCTAssertEqual(finished.id, target.id)
        XCTAssertEqual(finished.draftText, "整篇好了")
        XCTAssertEqual(tidied.compactMap { $0["text"] as? String }, ["原本的。\n\n補的。"])
        XCTAssertNil(try store.load(id: added.id))
    }

    func test補錄做到一半額度用完_併回有文字稿的原篇_之後接著做() async throws {
        let original = Transcript(durationSeconds: 60, rawText: "原本", draftText: "原本。")
        let target = try saved(titled(original))
        let added = try saved(Transcript(durationSeconds: 30, rawText: raw))
        let quota = YuyinFixture.refusal("quota", extra: #","unit":"chars","need":1000,"left":0"#)
        FakeYuyinServer.reply("/v1/tidy", done("一"), .http(status: 402, body: quota))
        let queue = try makeQueue()
        queue.appendTargetsByTranscript[added.id] = .init(transcriptID: target.id, insertion: nil)
        guard case let .outOfAllowance(merged, _) = await queue.polishOrNotifyRaw(added) else {
            return XCTFail("應該是免費字數用完")
        }
        XCTAssertEqual(merged.id, target.id)
        XCTAssertEqual(merged.untidiedRest, [TidyRoundTests.sentences("丙")])

        FakeYuyinServer.reply("/v1/tidy", done("二"))
        guard case let .finished(finished) = await queue.polishOnRequest(merged) else {
            return XCTFail("應該接著整理完")
        }
        XCTAssertEqual(finished.draftText, "原本。\n\n一\n\n二")
        XCTAssertEqual(tidied.count, 3)
    }

    // MARK: - 垃圾桶

    func test整理中丟進垃圾桶_整理好存在垃圾桶_不放回清單() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: raw))
        FakeYuyinServer.reply("/v1/tidy", done("一"), done("二"))
        let id = transcript.id
        FakeYuyinServer.onRequest { path in
            if path == "/v1/tidy" {
                try? TranscriptStore().moveToTrash(id: id)
            }
        }
        guard case .finished = try await makeQueue().retryPolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertNil(try store.load(id: id))
        let trashed = try XCTUnwrap(store.loadFromTrash(id: id))
        XCTAssertEqual(trashed.draftText, "一\n\n二")
        XCTAssertNil(trashed.tidyRound)
        XCTAssertEqual(FakeYuyinServer.received("/v1/title").count, 0, "垃圾桶裡的不取標題")
    }

    // MARK: - 換路線

    func test伺服器做到一半換回自己的金鑰_只送剩下的() async throws {
        let transcript = try saved(titled(Transcript(durationSeconds: 60, rawText: raw)))
        FakeYuyinServer.reply("/v1/tidy", done("一"), .failure(.notConnectedToInternet))
        guard case .polishFailed = try await makeQueue().retryPolish(transcript) else {
            return XCTFail("第二塊斷線，應該沒整理成")
        }
        let before = tidied.count
        FakeOpenAIServer.reply = .http(status: 200, body: claude("二"))
        let queue = try makeQueue(route: .ownKey)
        guard case let .finished(finished) = await queue.retryPolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertEqual(finished.draftText, "一\n\n二")
        XCTAssertNil(finished.tidyRound)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)
        XCTAssertEqual(tidied.count, before)
    }

    func test自己的金鑰做到一半換到伺服器_只送剩下的() async throws {
        let transcript = try saved(titled(Transcript(durationSeconds: 60, rawText: raw)))
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: claude("一"))]
        FakeOpenAIServer.reply = .http(status: 401, body: "")
        guard case .polishFailed = try await makeQueue(route: .ownKey).retryPolish(transcript)
        else {
            return XCTFail("第二塊應該失敗")
        }
        FakeYuyinServer.reply("/v1/tidy", done("二"))
        guard case let .finished(finished) = try await makeQueue().retryPolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertEqual(finished.draftText, "一\n\n二")
        let sent = tidied.compactMap { $0["text"] as? String }
        XCTAssertEqual(sent, [TidyRoundTests.sentences("丙")])
    }

    // MARK: - 重轉

    func test有文字稿的重轉_第二塊斷線_再按不重轉也不重送第一塊() async throws {
        var old = titled(Transcript(durationSeconds: 60, rawText: "舊口語。"))
        old.applyPolish("舊稿。", model: "m", style: .keepVoice)
        let transcript = try saved(old)
        try writeRecording(for: transcript)
        FakeOpenAIServer.reply = .http(status: 200, body: #"{"text":"\#(raw)"}"#)
        FakeYuyinServer.reply("/v1/tidy", done("一"), .failure(.notConnectedToInternet))
        guard case .polishFailed = try await makeQueue().retranscribe(transcript) else {
            return XCTFail("第二塊斷線，應該沒整理成")
        }
        let kept = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertEqual(kept.rawText, "舊口語。")
        XCTAssertEqual(kept.draftText, "舊稿。")
        let sent = try XCTUnwrap(tidied.last)
        let before = tidied.count

        FakeYuyinServer.reply("/v1/tidy", done("二"))
        guard case let .finished(finished) = try await makeQueue().retranscribe(transcript) else {
            return XCTFail("應該換好")
        }
        XCTAssertEqual(finished.rawText, raw)
        XCTAssertEqual(finished.draftText, "一\n\n二")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "不重轉")
        XCTAssertEqual(tidied.count, before + 1)
        XCTAssertEqual(tidied[before]["request_id"] as? String, sent["request_id"] as? String)
        XCTAssertEqual(Set(tidied.compactMap { $0["batch_id"] as? String }).count, 1)
    }
}

// MARK: - 工具

private extension TidyFlowTests {
    var tidied: [[String: Any]] {
        FakeYuyinServer.received("/v1/tidy").map(\.json)
    }

    func done(_ text: String) -> FakeYuyinServer.Reply {
        .http(status: 200, body: #"{"ok":true,"text":"\#(text)"}"#)
    }

    func refused(_ code: String) -> FakeYuyinServer.Reply {
        .http(status: 503, body: YuyinFixture.refusal(code))
    }

    func claude(_ text: String) -> String {
        #"{"content":[{"type":"text","text":"\#(text)"}],"stop_reason":"end_turn"}"#
    }

    /// 有標題的整理完不會再去取標題。
    func titled(_ transcript: Transcript) -> Transcript {
        var named = transcript
        named.title = "標題"
        return named
    }

    func saved(_ transcript: Transcript) throws -> Transcript {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        return transcript
    }

    /// 一分鐘的靜音，只送一次轉錄。
    func writeRecording(for transcript: Transcript) throws {
        let url = try RetainedRecordings().url(for: transcript.id)
        var writer = try WAVFileWriter(creatingAt: url)
        try writer.append(pcm: Data(repeating: 0, count: 60 * 32000))
        try writer.finish()
    }

    /// 錄到一半、口語稿都轉好了的進度檔。
    func liveRecording(_ job: RecordingTranscriptionJob) throws -> URL {
        let name = "live-\(UUID().uuidString).wav"
        let recording = FileManager.default.temporaryDirectory.appending(path: name)
        var progress = RecordingTranscriptionJob.Progress()
        progress.segmentTexts[0] = raw
        try job.saveProgress(progress, for: recording)
        return recording
    }

    /// 同一個測試裡叫兩次，設定沿用同一份，等於重新開 App。
    func makeQueue(route: AIRoute = .server) throws -> TranscriptionQueue {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.polishStyle = .keepVoice
        settings.transcriptionEngine = .openAI
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = OpenAIClient(session: URLSession(configuration: configuration))
        return try TranscriptionQueue(
            transcriber: Transcriber(client: client, retryBaseDelaySeconds: 0.01),
            polisher: YuyinFixture.polisher(route: route),
            settings: settings
        )
    }
}
