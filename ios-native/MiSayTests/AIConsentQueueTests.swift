@testable import MiSay
import XCTest

/// 2026-12-20 同意：整理流水那一半。錄音中不送、口語稿留著、不算失敗，同意了接著做。
/// 只准在模擬器跑：會存假金鑰、寫進歷史資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class AIConsentQueueTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let settings = AppSettings.shared
    private let suiteName = "AIConsentQueueTests"
    private let reply = #"{"content":[{"type":"text","text":"稿。"}],"stop_reason":"end_turn"}"#
    private let title = #"{"content":[{"type":"text","text":"{\"title\":\"早起\"}"}],"#
        + #""stop_reason":"end_turn"}"#
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-同意用")
        settings.resetAIConsent()
        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        savedIDs = []
    }

    override func tearDown() async throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            try? store.delete(id: id)
        }
    }

    /// 2026-12-25 錄完先問要不要留：錄音中還沒人按「留下」，同意了也一塊都不送（以前這裡會送第一塊）。
    func test錄音中_還沒問_收回_同意了都不送() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let live = directory.appending(path: "live.wav")
        var writer = try WAVFileWriter(creatingAt: live)
        // 12 分鐘才切得出錄完的段（每段最長 330 秒）；太短的話沒有東西可送，漏了也看不出來。
        try writer.append(pcm: Data(repeating: 0, count: 12 * 60 * 32000))
        let segments = try WAVSegmenter.finishedSegments(ofLive: live)
        XCTAssertEqual(segments.count, 2)
        let finalURL = directory.appending(path: "final.wav")
        let job = RecordingTranscriptionJob()
        let sentence = String(repeating: "字", count: 999) + "。"
        let queue = try makeQueue()

        for engine in [TranscriptionEngine.appleOnDevice, .openAI] {
            queue.settings.transcriptionEngine = engine
            for answer in [AIConsent.notAsked, .declined, .granted] {
                switch answer {
                case .notAsked: settings.resetAIConsent()
                case .declined: settings.declineAIConsent()
                case .granted: settings.grantAIConsent()
                }
                // 第一段轉好了、夠潤飾一塊；第二段還沒轉。每一輪都從這裡開始，才都有東西可漏。
                var progress = RecordingTranscriptionJob.Progress()
                progress.adopt(segments)
                progress.segmentTexts[0] = String(repeating: sentence, count: 3)
                try job.saveProgress(progress, for: finalURL)

                await queue.runLiveRound(ofLive: live, progressAt: finalURL)
                XCTAssertEqual(FakeOpenAIServer.requestCount, 0, "\(engine) \(answer)")
                XCTAssertEqual(try job.loadProgress(for: finalURL).polishedDrafts, [])
            }
        }
    }

    func test不同意_口語稿留著_不算失敗_同意後接著整理() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: "口語稿。"))
        settings.declineAIConsent()
        let queue = try makeQueue()
        let outcome = await queue.retryPolish(transcript)
        guard case let .awaitingConsent(kept) = outcome else {
            return XCTFail("應該是留口語稿，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(kept.id, transcript.id)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
        XCTAssertEqual(try store.load(id: transcript.id)?.rawText, "口語稿。")
        XCTAssertEqual(
            RecordingResultView.feedback(for: .keptRaw(kept)),
            RecordingResultView.feedback(for: .finished(kept, isCopied: false)),
            "不准震失敗那一下"
        )

        settings.grantAIConsent()
        guard case .finished = await queue.retryPolish(transcript) else {
            return XCTFail("同意後應該整理得完")
        }
        XCTAssertEqual(try store.load(id: transcript.id)?.draftText, "稿。")
    }

    func test取標題送到一半收回_標題不填_整理好的留著() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: "口語稿。"))
        settings.grantAIConsent()
        FakeOpenAIServer.queuedReplies = [
            .http(status: 200, body: reply),
            .http(status: 200, body: title),
        ]
        FakeOpenAIServer.onRequest = {
            if FakeOpenAIServer.requestCount == 2 {
                UserDefaults.standard.set(
                    AIConsent.declined.rawValue,
                    forKey: AIConsent.defaultsKey
                )
            }
        }
        guard case let .finished(done) = try await makeQueue().retryPolish(transcript) else {
            return XCTFail("整理在收回之前就做完了")
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
        XCTAssertEqual(done.draftText, "稿。")
        XCTAssertNil(try store.load(id: transcript.id)?.title)
    }

    func test不同意_接著錄的那段用口語稿接回原篇_還沒問就先留著() async throws {
        let target = try saved(Transcript(durationSeconds: 60, rawText: "原", draftText: "原篇。"))
        let added = try saved(Transcript(durationSeconds: 30, rawText: "補錄口語。"))
        let queue = try makeQueue()
        queue.appendTargetsByTranscript[added.id] = TranscriptionQueue.AppendTarget(
            transcriptID: target.id,
            insertion: nil
        )
        _ = await queue.retryPolish(added)
        XCTAssertNotNil(try store.load(id: added.id), "還沒決定，先留成獨立一篇")

        settings.declineAIConsent()
        guard case let .awaitingConsent(merged) = await queue.retryPolish(added) else {
            return XCTFail("應該接回原篇")
        }
        XCTAssertEqual(merged.id, target.id)
        XCTAssertEqual(try store.load(id: target.id)?.draftText, "原篇。\n\n補錄口語。")
        XCTAssertNil(try store.load(id: added.id))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    // MARK: - 工具

    private func saved(_ transcript: Transcript) throws -> Transcript {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        return transcript
    }

    private func makeQueue() throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let session = URLSession(configuration: configuration)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return TranscriptionQueue(
            // 轉錄也接假的伺服器：真的漏送時數得到，也不會連出去。
            transcriber: Transcriber(
                client: OpenAIClient(session: session),
                retryBaseDelaySeconds: 0.01
            ),
            polisher: Polisher(
                client: ClaudeClient(session: session),
                retryBaseDelaySeconds: 0.01,
                route: { .ownKey }
            ),
            settings: AppSettings(defaults: defaults)
        )
    }
}
