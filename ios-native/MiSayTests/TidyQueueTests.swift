@testable import MiSay
import XCTest

/// 走芋音伺服器的整理流水（2026-12-25）：重送同一份、接著做、額度不夠的各種結局、不自動重跑。
/// 只准在模擬器跑：會改同意設定、寫進歷史資料夾；每條自己清掉自己存的那一篇。
@MainActor
final class TidyQueueTests: XCTestCase {
    private let store = TranscriptStore()
    private let suiteName = "TidyQueueTests"
    private let raw = TidyRoundTests.sentences("甲乙丙丁戊")
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        YuyinFixture.setUp()
        UserDefaults().removePersistentDomain(forName: suiteName)
        FakeYuyinServer.reply("/v1/status", .http(status: 500, body: ""))
        FakeYuyinServer.reply("/v1/title", .http(status: 200, body: #"{"ok":true,"title":"標題"}"#))
    }

    override func tearDown() async throws {
        YuyinFixture.tearDown()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            try? store.delete(id: id)
        }
    }

    // MARK: - 編號

    func test斷線後重開App_重送一模一樣的內容_詞彙也是當時的() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: raw))
        FakeYuyinServer.reply("/v1/tidy", done("一"), .failure(.notConnectedToInternet))
        let first = try makeQueue()
        first.settings.vocabulary = ["舊詞"]
        guard case .polishFailed = await first.retryPolish(transcript) else {
            return XCTFail("第二塊斷線，應該是沒整理成")
        }
        let sent = try XCTUnwrap(tidied.last)
        let kept = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertEqual(kept.polishedChunks, ["一"])
        XCTAssertNil(kept.tidyRound?.stoppedAt, "斷線可以自動接著做")

        let before = tidied.count
        FakeYuyinServer.reply("/v1/tidy", done("二"), done("三"))
        let second = try makeQueue()
        second.settings.vocabulary = ["舊詞", "新詞"]
        guard case let .finished(finished) = await second.retryPolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertEqual(finished.draftText, "一\n\n二\n\n三")
        XCTAssertNil(finished.tidyRound)
        let again = tidied[before]
        for key in ["request_id", "batch_id", "text", "style"] {
            XCTAssertEqual(again[key] as? String, sent[key] as? String, key)
        }
        XCTAssertEqual(again["vocabulary"] as? [String], ["舊詞"])
        XCTAssertEqual(tidied.count, before + 2, "做好的第一塊不重送")
        XCTAssertEqual(Set(tidied.compactMap { $0["batch_id"] as? String }).count, 1)
    }

    func test被拒絕就停_不自動再送_按了用新編號再送() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: "一小段。"))
        FakeYuyinServer.reply("/v1/tidy", refused("already_done"))
        let queue = try makeQueue()
        guard case .polishFailed = await queue.retryPolish(transcript) else {
            return XCTFail("應該沒整理成")
        }
        XCTAssertEqual(tidied.count, 1)
        let kept = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertFalse(queue.canResumePolish(kept, since: .distantPast))

        FakeYuyinServer.reply("/v1/tidy", done("好了"))
        guard case .finished = await queue.retryPolish(transcript) else {
            return XCTFail("應該整理完")
        }
        let ids = tidied.compactMap { $0["request_id"] as? String }
        XCTAssertEqual(Set(ids).count, 2)
        XCTAssertEqual(tidied[0]["batch_id"] as? String, tidied[1]["batch_id"] as? String)
    }

    // MARK: - 額度不夠

    func testPlus點數不夠整篇_一塊都不送_留口語稿() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: raw))
        FakeYuyinServer.reply("/v1/status", plus(left: 16))
        let queue = try makeQueue()
        guard case let .outOfAllowance(kept, shortage) = await queue.retryPolish(transcript) else {
            return XCTFail("應該是點數不夠")
        }
        XCTAssertEqual(tidied.count, 0)
        XCTAssertNil(kept.draftText)
        XCTAssertEqual(shortage.plan, .plus)
        XCTAssertEqual(shortage.need, 17)
        XCTAssertEqual(shortage.left, 16)
        XCTAssertEqual(shortage.tidiedCharacters, 0)
        XCTAssertEqual(shortage.untidiedCharacters, 5000)
        let stored = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertFalse(queue.canResumePolish(stored, since: .distantPast))
    }

    func test免費剩0_不送() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: raw))
        FakeYuyinServer.reply("/v1/status", free(left: 0))
        let outcome = try await makeQueue().retryPolish(transcript)
        guard case let .outOfAllowance(_, shortage) = outcome else {
            return XCTFail("應該是免費字數用完")
        }
        XCTAssertEqual(tidied.count, 0)
        XCTAssertEqual(shortage.plan, .free)
        XCTAssertNotNil(shortage.nextAt)
    }

    func test免費用完_切短再送一次_前段文字稿接口語稿_之後同一輪接著做() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: raw))
        FakeYuyinServer.reply("/v1/tidy", done("一"), quota(left: 1500), done("二"))
        let queue = try makeQueue()
        guard case let .outOfAllowance(kept, shortage) = await queue.retryPolish(transcript) else {
            return XCTFail("應該是免費字數用完")
        }
        XCTAssertEqual(tidied.count, 3)
        XCTAssertEqual(tidied[2]["text"] as? String, TidyRoundTests.sentences("丙"))
        XCTAssertNotEqual(tidied[1]["request_id"] as? String, tidied[2]["request_id"] as? String)
        XCTAssertEqual(kept.draftText, "一\n\n二\n\n" + TidyRoundTests.sentences("丁戊"))
        XCTAssertEqual(shortage.tidiedCharacters, 3000)
        XCTAssertEqual(shortage.untidiedCharacters, 2000)
        XCTAssertEqual(kept.untidiedCharacters, 2000)

        var edited = try XCTUnwrap(store.load(id: transcript.id))
        edited.draftText = edited.draftText?.replacingOccurrences(of: "一", with: "手改")
        try store.save(edited)
        FakeYuyinServer.reply("/v1/tidy", done("三"))
        guard case let .finished(finished) = await queue.polishOnRequest(kept) else {
            return XCTFail("應該接著整理完")
        }
        XCTAssertEqual(finished.draftText, "手改\n\n二\n\n三")
        XCTAssertFalse(finished.isPartlyTidied)
        XCTAssertEqual(tidied[3]["batch_id"] as? String, tidied[0]["batch_id"] as? String)
        XCTAssertTrue(queue.retranscribing.isEmpty)
        XCTAssertTrue(queue.inFlight.isEmpty)
    }

    func test後段被手改過_接著整理一個字都不送() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: raw))
        FakeYuyinServer.reply("/v1/tidy", done("一"), quota(left: 0))
        let queue = try makeQueue()
        guard case let .outOfAllowance(kept, _) = await queue.retryPolish(transcript) else {
            return XCTFail("應該是免費字數用完")
        }
        XCTAssertEqual(tidied.count, 2, "剩 0 不切短再送")
        var edited = kept
        edited.draftText = "我自己重寫了後面。"
        try store.save(edited)
        guard case let .finished(finished) = await queue.polishOnRequest(kept) else {
            return XCTFail("沒有要整理的，照樣算好了")
        }
        XCTAssertEqual(finished.draftText, "我自己重寫了後面。")
        XCTAssertEqual(tidied.count, 2)
    }

    // MARK: - 再整理一次

    func test再整理做到一半失敗_文字稿不動_再按只送剩下的() async throws {
        var polished = Transcript(durationSeconds: 60, rawText: "口語")
        polished.applyPolish(raw, model: "m", style: .keepVoice)
        let transcript = try saved(polished)
        FakeYuyinServer.reply("/v1/tidy", done("一"), refused("cut_off"))
        guard case .polishFailed = try await makeQueue().repolish(transcript) else {
            return XCTFail("第二塊被拒，應該沒整理成")
        }
        XCTAssertEqual(try store.load(id: transcript.id)?.draftText, raw)

        FakeYuyinServer.reply("/v1/tidy", done("二"), done("三"))
        guard case let .finished(finished) = try await makeQueue().repolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertEqual(finished.draftText, "一\n\n二\n\n三")
        XCTAssertNil(finished.repolishRound)
        XCTAssertEqual(tidied.count, 4)
        XCTAssertEqual(tidied[1]["request_id"] as? String, tidied[2]["request_id"] as? String)
        XCTAssertEqual(Set(tidied.compactMap { $0["batch_id"] as? String }).count, 1)
    }

    func test再整理免費字數不夠整份_不送() async throws {
        var polished = Transcript(durationSeconds: 60, rawText: "口語")
        polished.applyPolish(raw, model: "m", style: .keepVoice)
        let transcript = try saved(polished)
        FakeYuyinServer.reply("/v1/status", free(left: 2400))
        guard case let .outOfAllowance(kept, shortage) = try await makeQueue().repolish(transcript)
        else {
            return XCTFail("應該是免費字數不夠")
        }
        XCTAssertEqual(kept.draftText, raw)
        XCTAssertEqual(shortage.tidiedCharacters, 0)
        XCTAssertEqual(tidied.count, 0)
    }
}

// MARK: - 錄音中先整理

extension TidyQueueTests {
    func test錄音中額度用完就停_停止後同一個批號接著做() async throws {
        let job = RecordingTranscriptionJob()
        let recording = try liveRecording(job)
        defer { job.cleanUp(recordingAt: recording) }
        FakeYuyinServer.reply("/v1/tidy", done("一"), quota(left: 0))
        let queue = try makeQueue()

        await queue.polishFinishedChunks(job: job, progressAt: recording)
        await queue.polishFinishedChunks(job: job, progressAt: recording)
        XCTAssertEqual(tidied.count, 2, "停到這次錄音結束，不每輪再送")

        var transcript = Transcript(durationSeconds: 60, rawText: raw)
        try queue.adoptLiveTidy(into: &transcript, job: job, recordingAt: recording)
        XCTAssertEqual(transcript.polishedChunks, ["一"])
        XCTAssertNil(transcript.tidyRound?.stoppedAt, "按停止之後可以再送一次")
        _ = try saved(transcript)
        FakeYuyinServer.reply("/v1/tidy", done("二"), done("三"))
        guard case let .finished(finished) = await queue.retryPolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertEqual(finished.draftText, "一\n\n二\n\n三")
        XCTAssertEqual(Set(tidied.compactMap { $0["batch_id"] as? String }).count, 1)
    }

    func test按停止那刻正在送的那塊_停止後用同一個編號() async throws {
        let job = RecordingTranscriptionJob()
        let recording = try liveRecording(job)
        defer { job.cleanUp(recordingAt: recording) }
        FakeYuyinServer.reply("/v1/tidy", .failure(.notConnectedToInternet))
        let queue = try makeQueue()
        await queue.polishFinishedChunks(job: job, progressAt: recording)
        let sent = try XCTUnwrap(tidied.last)
        let before = tidied.count

        var transcript = Transcript(durationSeconds: 60, rawText: raw)
        try queue.adoptLiveTidy(into: &transcript, job: job, recordingAt: recording)
        _ = try saved(transcript)
        FakeYuyinServer.reply("/v1/tidy", done("好"))
        guard case .finished = await queue.retryPolish(transcript) else {
            return XCTFail("應該整理完")
        }
        XCTAssertEqual(tidied[before]["request_id"] as? String, sent["request_id"] as? String)
        XCTAssertEqual(tidied[before]["batch_id"] as? String, sent["batch_id"] as? String)
    }
}

extension TidyQueueTests {
    private var tidied: [[String: Any]] {
        FakeYuyinServer.received("/v1/tidy").map(\.json)
    }

    /// 錄到一半、整篇口語稿都轉好了的進度檔。
    private func liveRecording(_ job: RecordingTranscriptionJob) throws -> URL {
        let name = "live-\(UUID().uuidString).wav"
        let recording = FileManager.default.temporaryDirectory.appending(path: name)
        var progress = RecordingTranscriptionJob.Progress()
        progress.segmentTexts[0] = raw
        try job.saveProgress(progress, for: recording)
        return recording
    }

    private func makeQueue() throws -> TranscriptionQueue {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.polishStyle = .keepVoice
        return try TranscriptionQueue(polisher: YuyinFixture.polisher(), settings: settings)
    }

    private func saved(_ transcript: Transcript) throws -> Transcript {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        return transcript
    }

    private func done(_ text: String) -> FakeYuyinServer.Reply {
        .http(status: 200, body: #"{"ok":true,"text":"\#(text)"}"#)
    }

    private func refused(_ code: String) -> FakeYuyinServer.Reply {
        .http(status: 409, body: YuyinFixture.refusal(code))
    }

    private func quota(left: Int) -> FakeYuyinServer.Reply {
        let extra = #","unit":"chars","need":2000,"left":\#(left),"next_at":1798732800"#
        return .http(status: 402, body: YuyinFixture.refusal("quota", extra: extra))
    }

    private func free(left: Int) -> FakeYuyinServer.Reply {
        let body = ServerStatusTests.free
            .replacingOccurrences(of: #""left_chars":2400"#, with: #""left_chars":\#(left)"#)
        return .http(status: 200, body: body)
    }

    private func plus(left: Int) -> FakeYuyinServer.Reply {
        let body = ServerStatusTests.monthly
            .replacingOccurrences(of: #"{"left":575"#, with: #"{"left":\#(left)"#)
        return .http(status: 200, body: body)
    }
}
