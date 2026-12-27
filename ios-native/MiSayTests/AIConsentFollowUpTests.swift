@testable import MiSay
import XCTest

/// 2026-12-20 同意的審查修正：補錄接回原篇、重新轉錄不丟舊稿、點名的那篇續做、不重複問。
/// 只准在模擬器跑：會存假金鑰、寫進歷史與待轉錄資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class AIConsentFollowUpTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let consent = AppSettings.shared
    private let suiteName = "AIConsentFollowUpTests"
    private let polished = #"{"content":[{"type":"text","text":"稿。"}],"stop_reason":"end_turn"}"#
    private let spoken = #"{"text":"補錄口語。"}"#
    private var savedIDs: [UUID] = []
    private var recordings: [URL] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-同意用")
        consent.resetAIConsent()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        savedIDs = []
        recordings = []
    }

    override func tearDown() async throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            let merged = try store.load(id: id)?.mergedRecordings ?? []
            for recordingID in [id] + merged.map(\.id) {
                let retained = try RetainedRecordings().url(for: recordingID)
                let progress = RecordingTranscriptionJob.progressURL(for: retained)
                try? FileManager.default.removeItem(at: retained)
                try? FileManager.default.removeItem(at: progress)
            }
            try? store.delete(id: id)
        }
        for recording in recordings {
            try? FileManager.default.removeItem(at: recording)
            try? RecordingDecisions().clear(forRecordingAt: recording)
        }
    }

    // MARK: - 補錄接回原篇

    func test沒有畫面可以問_補錄用口語稿接回原篇_只接一次() async throws {
        let target = try saved(Transcript(durationSeconds: 60, rawText: "原", draftText: "原篇。"))
        let recording = try makeRecording()
        FakeOpenAIServer.reply = .http(status: 200, body: spoken)
        let queue = try makeQueue()
        queue.appendTargets[recording.lastPathComponent] = .init(
            transcriptID: target.id,
            insertion: nil
        )
        let others = try PendingRecordings().list().map(\.id)
        queue.refusedRecordings = Set(others).subtracting([recording.lastPathComponent])

        await queue.processPending()
        await queue.processPending()

        let merged = try XCTUnwrap(store.load(id: target.id))
        XCTAssertEqual(merged.draftText, "原篇。\n\n補錄口語。")
        let addedID = try XCTUnwrap(merged.mergedRecordings?.first?.id)
        XCTAssertEqual(merged.mergedRecordings?.count, 1)
        XCTAssertNil(try store.load(id: addedID), "獨立那一篇要刪掉")
        XCTAssertFalse(queue.hasUnfinishedAppend(to: target.id))
        XCTAssertEqual(FakeOpenAIServer.lastRequest?.url?.host(), "api.openai.com")
    }

    func test面板問過沒答應_補錄接回原篇_之後拿舊的那段再整理也不會多一篇() async throws {
        let target = try saved(Transcript(durationSeconds: 60, rawText: "原", draftText: "原篇。"))
        let added = try saved(Transcript(durationSeconds: 30, rawText: "補錄口語。"))
        let queue = try makeQueue()
        queue.appendTargetsByTranscript[added.id] = .init(transcriptID: target.id, insertion: nil)
        XCTAssertTrue(queue.canOfferConsent(for: added.id))
        queue.offeredConsent.insert(added.id)
        var closed = 0
        let panel = RecordingResultView(
            queue: queue,
            recordingURL: URL(fileURLWithPath: "/rec.wav"),
            captureGaps: .init(),
            onOpenTranscript: { _ in },
            returningTo: target.id,
            onClose: { closed += 1 }
        )

        panel.keepRaw(added)
        panel.keepRaw(added)
        XCTAssertEqual(closed, 1, "接回去了，面板自己收")
        XCTAssertEqual(try store.load(id: target.id)?.draftText, "原篇。\n\n補錄口語。")
        XCTAssertNil(try store.load(id: added.id))

        consent.grantAIConsent()
        guard case let .finished(original) = await queue.polishOnRequest(added) else {
            return XCTFail("應該回接好的原篇")
        }
        XCTAssertEqual(original.id, target.id)
        XCTAssertNil(try store.load(id: added.id), "不准又存出一篇")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    func test等著接的那段自己在整理_先不接_整理完才接() throws {
        let target = try saved(Transcript(durationSeconds: 60, rawText: "原", draftText: "原篇。"))
        let added = try saved(Transcript(durationSeconds: 30, rawText: "補錄口語。"))
        let queue = try makeQueue()
        queue.appendTargetsByTranscript[added.id] = .init(transcriptID: target.id, insertion: nil)
        queue.inFlight = [target.id.uuidString]
        XCTAssertEqual(queue.mergeIntoAppendTarget(added).id, added.id)

        queue.inFlight.insert(added.id.uuidString)
        queue.finishInFlight(target.id.uuidString)
        XCTAssertEqual(try store.load(id: target.id)?.draftText, "原篇。")
        XCTAssertNotNil(try store.load(id: added.id))

        queue.finishInFlight(added.id.uuidString)
        XCTAssertEqual(try store.load(id: target.id)?.draftText, "原篇。\n\n補錄口語。")
        XCTAssertNil(try store.load(id: added.id))
    }

    // MARK: - 重新轉錄

    func test重新轉錄_沒同意或轉到一半收回_舊稿一字不變() async throws {
        let transcript = try saved(
            Transcript(durationSeconds: 60, rawText: "舊口語。", draftText: "改好的舊稿。")
        )
        try writeSilence(to: RetainedRecordings().url(for: transcript.id))
        let file = try store.fileURL(for: transcript.id)
        let before = try Data(contentsOf: file)
        FakeOpenAIServer.reply = .http(status: 200, body: spoken)

        for isDeclined in [false, true] {
            if isDeclined {
                consent.declineAIConsent()
            }
            let outcome = try await makeQueue().retranscribe(transcript)
            XCTAssertEqual(outcome, .awaitingConsent(transcript))
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
        XCTAssertEqual(try Data(contentsOf: file), before)

        consent.grantAIConsent()
        FakeOpenAIServer.onRequest = {
            UserDefaults.standard.set(AIConsent.declined.rawValue, forKey: AIConsent.defaultsKey)
        }
        let outcome = try await makeQueue().retranscribe(transcript)
        XCTAssertEqual(outcome, .awaitingConsent(transcript))
        XCTAssertGreaterThan(FakeOpenAIServer.requestCount, 0, "有轉，只是沒換")
        XCTAssertEqual(FakeOpenAIServer.lastRequest?.url?.host(), "api.openai.com")
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    // MARK: - 續做

    func test點名的那篇中斷後續做_同意前錄的其他篇不送() async throws {
        let old = Date().addingTimeInterval(-3 * 24 * 60 * 60)
        let asked = try saved(Transcript(createdAt: old, durationSeconds: 60, rawText: "點名。"))
        let recent = Date().addingTimeInterval(-60)
        let other = try saved(Transcript(createdAt: recent, durationSeconds: 60, rawText: "其他。"))
        consent.grantAIConsent()
        let queue = try makeQueue()
        queue.settings.grantAIConsent()
        FakeOpenAIServer.reply = .failure(.cancelled)
        guard case .polishFailed = await queue.polishOnRequest(asked) else {
            return XCTFail("這次應該送不成")
        }

        // 重新開 App：流水和設定都是新的，只剩存起來的。
        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: polished)
        let reopened = try makeQueue()
        reopened.refusedRecordings = try Set(PendingRecordings().list().map(\.id))
        await reopened.processPending()
        XCTAssertEqual(try store.load(id: asked.id)?.draftText, "稿。")
        XCTAssertNil(try store.load(id: other.id)?.draftText)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2, "只有點名那篇的整理和取標題")
        XCTAssertFalse(reopened.settings.isCoveredByAIConsent(asked.id), "整理好就拿掉")
    }

    func test收回再同意_之前點名的不自動送() async throws {
        let asked = try saved(
            Transcript(
                createdAt: Date().addingTimeInterval(-60),
                durationSeconds: 60,
                rawText: "點名。"
            )
        )
        consent.grantAIConsent()
        let queue = try makeQueue()
        queue.settings.grantAIConsent()
        queue.settings.coverWithAIConsent(asked.id)
        queue.settings.declineAIConsent()
        queue.settings.grantAIConsent()
        queue.refusedRecordings = try Set(PendingRecordings().list().map(\.id))
        await queue.processPending()
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
        XCTAssertNil(try store.load(id: asked.id)?.draftText)
    }

    // MARK: - 不重複問

    func test先不要之後右滑整理_照常轉成口語稿_不再問() async throws {
        consent.declineAIConsent()
        FakeOpenAIServer.reply = .http(status: 200, body: spoken)
        let queue = try makeQueue()
        let outcome = try await queue.processOne(recordingAt: makeRecording())
        guard case let .awaitingConsent(kept) = outcome else {
            return XCTFail("應該留口語稿，拿到 \(String(describing: outcome))")
        }
        savedIDs.append(kept.id)
        XCTAssertFalse(queue.canOfferConsent(for: kept.id))
        XCTAssertEqual(try store.load(id: kept.id)?.rawText, "補錄口語。")
        XCTAssertEqual(FakeOpenAIServer.lastRequest?.url?.host(), "api.openai.com")
    }

    func test還沒問_同一篇只自動問一次_別篇照問() throws {
        let queue = try makeQueue()
        let first = UUID()
        XCTAssertTrue(queue.canOfferConsent(for: first))
        queue.offeredConsent.insert(first)
        XCTAssertFalse(queue.canOfferConsent(for: first))
        XCTAssertTrue(queue.canOfferConsent(for: UUID()))
    }
}

// MARK: - 工具

private extension AIConsentFollowUpTests {
    func saved(_ transcript: Transcript) throws -> Transcript {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        return transcript
    }

    /// 同一個測試裡叫兩次，設定沿用同一份，等於重新開 App。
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

    func makeRecording() throws -> URL {
        let url = try PendingRecordings().directoryURL()
            .appending(path: "rec-\(UUID().uuidString).wav")
        recordings.append(url)
        try writeSilence(to: url)
        // 這裡測的是留下之後的事。
        try RecordingDecisions().save(.kept, forRecordingAt: url)
        return url
    }

    /// 一分鐘的靜音：不到一段。
    func writeSilence(to url: URL) throws {
        var writer = try WAVFileWriter(creatingAt: url)
        try writer.append(pcm: Data(repeating: 0, count: 60 * 32000))
        try writer.finish()
    }
}
