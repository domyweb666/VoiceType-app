@testable import MiSay
import XCTest

/// 2026-12-20 從錄音重新轉錄：有文字稿的篇，新的兩份都好了才一次換；在那之前存檔一個位元組都不動。
/// 只准在模擬器跑：會存假金鑰、寫進歷史與留存錄音資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class RetranscribeTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let suiteName = "RetranscribeTests"
    private let spoken = #"{"text":"新的口語。"}"#
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-重轉用")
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

    // MARK: - 沒成功，舊稿一字不變

    func test整理時斷網或伺服器拒絕_存檔一個位元組都不動() async throws {
        let replies: [(FakeOpenAIServer.Reply, OpenAIClient.Failure)] = [
            (.failure(.notConnectedToInternet), .transport(.notConnectedToInternet)),
            (.http(status: 401, body: ""), .invalidAPIKey(statusCode: 401)),
            (.http(status: 402, body: ""), .quotaExhausted),
            (.http(status: 500, body: ""), .serverError(statusCode: 500)),
        ]
        for (reply, expected) in replies {
            for isEdited in [false, true] {
                let old = try savedOld(isEdited: isEdited)
                let before = try bytes(of: old)
                FakeOpenAIServer.reset()
                FakeOpenAIServer.queuedReplies = [.http(status: 200, body: spoken)]
                FakeOpenAIServer.reply = reply

                let queue = try makeQueue()
                let outcome = await queue.retranscribe(old)

                guard case let .polishFailed(_, failure) = outcome else {
                    return XCTFail("應該是整理失敗，拿到 \(String(describing: outcome))")
                }
                XCTAssertEqual(failure, expected)
                XCTAssertEqual(FakeOpenAIServer.lastRequest?.url?.host(), "api.anthropic.com")
                try assertUntouched(old, before)
                XCTAssertTrue(queue.retranscribing.isEmpty)
                XCTAssertTrue(queue.inFlight.isEmpty)
            }
        }
    }

    func test同意了但金鑰被刪_轉完就停_舊稿不動() async throws {
        let old = try savedOld()
        let before = try bytes(of: old)
        try APIKeyStore(.claude).delete()
        FakeOpenAIServer.reply = .http(status: 200, body: spoken)

        let outcome = try await makeQueue().retranscribe(old)

        guard case let .polishFailed(_, failure) = outcome else {
            return XCTFail("應該是整理失敗，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(failure, .missingAPIKey)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "只有轉錄，沒有送去整理")
        XCTAssertEqual(FakeOpenAIServer.lastRequest?.url?.host(), "api.openai.com")
        try assertUntouched(old, before)
    }

    func test整理到第二塊收回同意_舊稿不動() async throws {
        let old = try savedOld()
        let before = try bytes(of: old)
        let long = String(repeating: String(repeating: "字", count: 999) + "。", count: 3)
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: #"{"text":""# + long + #""}"#)]
        FakeOpenAIServer.reply = .http(status: 200, body: chat("新的文字稿。"))
        FakeOpenAIServer.onRequest = {
            if FakeOpenAIServer.requestCount == 3 {
                UserDefaults.standard.set(
                    AIConsent.declined.rawValue,
                    forKey: AIConsent.defaultsKey
                )
            }
        }

        let outcome = try await makeQueue().retranscribe(old)

        XCTAssertEqual(outcome, .awaitingConsent(old))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 3, "轉錄一次、整理兩塊")
        try assertUntouched(old, before)
    }

    func test整理途中存檔還是舊的_取消之後也是() async throws {
        let old = try savedOld()
        let before = try bytes(of: old)
        let arrived = expectation(description: "送去整理了")
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: spoken)]
        FakeOpenAIServer.reply = .never
        FakeOpenAIServer.onRequest = {
            if FakeOpenAIServer.requestCount == 2 {
                arrived.fulfill()
            }
        }
        let queue = try makeQueue()
        let run = Task { await queue.retranscribe(old) }
        await fulfillment(of: [arrived], timeout: 20)
        // App 在這時被殺，重開讀到的就是這份。
        try assertUntouched(old, before)

        run.cancel()
        _ = await run.value
        try assertUntouched(old, before)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
        XCTAssertTrue(queue.retranscribing.isEmpty)
    }

    func test一個字都沒轉出來_不送整理_舊稿不動() async throws {
        let old = try savedOld()
        let before = try bytes(of: old)
        FakeOpenAIServer.reply = .http(status: 200, body: #"{"text":" "}"#)
        let outcome = try await makeQueue().retranscribe(old)
        XCTAssertEqual(outcome, .recordingUnreadable)
        XCTAssertEqual(FakeOpenAIServer.lastRequest?.url?.host(), "api.openai.com")
        try assertUntouched(old, before)
    }

    // MARK: - 成功才換

    func test失敗後再按一次_不用重轉_兩份一起換新_舊的留一版() async throws {
        let old = try savedOld()
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: spoken)]
        FakeOpenAIServer.reply = .http(status: 401, body: "")
        _ = try await makeQueue().retranscribe(old)

        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: chat("新的文字稿。"))
        let outcome = try await makeQueue().retranscribe(old)

        guard case let .finished(updated) = outcome else {
            return XCTFail("應該換好，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(updated.id, old.id)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "轉好的段沿用，有標題不再取")
        XCTAssertEqual(FakeOpenAIServer.lastRequest?.url?.host(), "api.anthropic.com")
        let stored = try XCTUnwrap(store.load(id: old.id))
        XCTAssertEqual(stored.rawText, "新的口語。")
        XCTAssertEqual(stored.draftText, "新的文字稿。")
        XCTAssertEqual(stored.originalDraft, "新的文字稿。")
        XCTAssertEqual(stored.versions?.map(\.text), ["更早的一版。", "AI 整理的舊稿。"])
        XCTAssertEqual(stored.title, "舊標題")
        XCTAssertEqual(stored.marks, [3])
        XCTAssertEqual(stored.polishCount, old.polishCount + 1)
        let recording = try RetainedRecordings().url(for: old.id)
        let progress = RecordingTranscriptionJob.progressURL(for: recording)
        XCTAssertFalse(FileManager.default.fileExists(atPath: progress.path), "換好才清進度檔")
        XCTAssertTrue(FileManager.default.fileExists(atPath: recording.path))
    }

    func test只有口語稿的篇照舊_先換口語稿_整理失敗也留著新的() async throws {
        let raw = Transcript(durationSeconds: 60, rawText: "舊口語。")
        try save(raw)
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: spoken)]
        FakeOpenAIServer.reply = .http(status: 401, body: "")
        guard case .polishFailed = try await makeQueue().retranscribe(raw) else {
            return XCTFail("應該是整理失敗")
        }
        let stored = try XCTUnwrap(store.load(id: raw.id))
        XCTAssertEqual(stored.rawText, "新的口語。")
        XCTAssertNil(stored.draftText)
    }

    // MARK: - 要講的話

    func test有文字稿的篇_每種沒成功都有話講_成功和取消沒有() {
        let old = Transcript(durationSeconds: 60, rawText: "口語", draftText: "稿")
        let failed: [TranscriptionQueue.Outcome] = [
            .polishFailed(old, .missingAPIKey),
            .transcriptionFailed(.timedOut),
            .onDeviceTranscriptionFailed(.analysisFailed),
            .recordingUnreadable,
            .progressUnreadable,
            .storageFailed,
            .draftNotSaved(old),
        ]
        for outcome in failed {
            let message = TranscriptDetailView.retranscribeFailure(outcome) ?? ""
            XCTAssertTrue(message.hasPrefix(TranscriptDetailView.retranscribeFailedNote))
            XCTAssertGreaterThan(message.count, TranscriptDetailView.retranscribeFailedNote.count)
        }
        XCTAssertNotNil(TranscriptDetailView.retranscribeFailure(.awaitingConsent(old)))
        XCTAssertNil(TranscriptDetailView.retranscribeFailure(.finished(old)))
        XCTAssertNil(TranscriptDetailView.retranscribeFailure(nil))
    }
}

// MARK: - 工具

private extension RetranscribeTests {
    /// 預設是沒手改過的：文字稿跟 AI 剛整理好的一樣，`keepVersion` 不會留它。
    func savedOld(isEdited: Bool = false) throws -> Transcript {
        var old = Transcript(durationSeconds: 60, rawText: "舊口語。")
        old.applyPolish("AI 整理的舊稿。", model: "m", style: .keepVoice)
        old.versions = [DraftVersion(text: "更早的一版。")]
        old.title = "舊標題"
        old.marks = [3]
        old.possiblyMissingSegments = [1]
        if isEdited {
            old.draftText = "手改過的舊稿。"
        }
        try save(old)
        return old
    }

    func save(_ transcript: Transcript) throws {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        // 一分鐘的靜音：不到一段，整筆只送一次轉錄。
        var writer = try WAVFileWriter(creatingAt: RetainedRecordings().url(for: transcript.id))
        try writer.append(pcm: Data(repeating: 0, count: 60 * 32000))
        try writer.finish()
    }

    func bytes(of transcript: Transcript) throws -> Data {
        try Data(contentsOf: store.fileURL(for: transcript.id))
    }

    func assertUntouched(
        _ old: Transcript,
        _ before: Data,
        line: UInt = #line
    ) throws {
        XCTAssertEqual(try bytes(of: old), before, line: line)
        let stored = try XCTUnwrap(store.load(id: old.id), line: line)
        XCTAssertEqual(stored.rawText, old.rawText, line: line)
        XCTAssertEqual(stored.draftText, old.draftText, line: line)
        XCTAssertEqual(stored.versions?.map(\.text), old.versions?.map(\.text), line: line)
        XCTAssertEqual(stored.marks, old.marks, line: line)
    }

    func chat(_ content: String) -> String {
        #"{"content":[{"type":"text","text":""# + content
            + #""}],"stop_reason":"end_turn"}"#
    }

    func makeQueue() throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let session = URLSession(configuration: configuration)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.transcriptionEngine = .openAI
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
}
