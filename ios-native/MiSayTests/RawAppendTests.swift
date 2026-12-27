@testable import MiSay
import XCTest

/// 2026-12-20 只有口語稿的篇：補錄不准被當成整理過、取消了不准自己再送、沒升起來的詢問不算問過。
/// 只准在模擬器跑：會存假金鑰、寫進歷史資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class RawAppendTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let consent = AppSettings.shared
    private let suiteName = "RawAppendTests"
    private let polished = #"{"content":[{"type":"text","text":"稿。"}],"stop_reason":"end_turn"}"#
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-補錄用")
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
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

    // MARK: - 補錄

    func test先不要的人連補兩段_只接口語稿_錄音不清_同意後整篇整理得到() async throws {
        consent.declineAIConsent()
        var original = Transcript(durationSeconds: 60, rawText: "原本的。")
        original.title = "標題"
        let target = try saved(original)
        let queue = try makeQueue()
        for text in ["補一。", "補二。"] {
            let added = try saved(Transcript(durationSeconds: 30, rawText: text))
            queue.appendTargetsByTranscript[added.id] = .init(
                transcriptID: target.id,
                insertion: nil
            )
            guard case let .awaitingConsent(merged) = await queue.retryPolish(added) else {
                return XCTFail("應該用口語稿接回原篇")
            }
            XCTAssertEqual(merged.id, target.id)
            XCTAssertNil(try store.load(id: added.id))
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)

        let stored = try XCTUnwrap(store.load(id: target.id))
        XCTAssertEqual(stored.rawText, "原本的。\n\n補一。\n\n補二。")
        XCTAssertNil(stored.draftText)
        XCTAssertNil(stored.originalDraft)
        XCTAssertNil(stored.learnedDraft)
        XCTAssertEqual(stored.durationSeconds, 120)
        XCTAssertTrue(TranscriptionQueue.needsPolishResume(stored, since: stored.createdAt))
        XCTAssertEqual(doomedAfterMonth(stored), [], "原篇的錄音不准被 7 天那條清掉")

        consent.grantAIConsent()
        FakeOpenAIServer.reply = .http(status: 200, body: polished)
        guard case .finished = await queue.polishOnRequest(stored) else {
            return XCTFail("同意後應該整理得完")
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)
        let sent = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let body = try XCTUnwrap(String(bytes: sent, encoding: .utf8))
        for text in ["原本的。", "補一。", "補二。"] {
            XCTAssertTrue(body.contains(text), "整篇一起送")
        }
        let done = try XCTUnwrap(store.load(id: target.id))
        XCTAssertEqual(done.draftText, "稿。")
        XCTAssertEqual(done.rawText, stored.rawText)
    }

    func test兩邊都只有口語稿_游標處插進口語稿_字和順序都在() {
        let text = "第一句。第二句。"
        var target = Transcript(durationSeconds: 60, rawText: text, polishedChunks: ["甲"])
        let added = Transcript(durationSeconds: 30, rawText: "補的。")
        let point = InsertionPoint(offset: 4, in: text)
        XCTAssertFalse(TranscriptionQueue.append(added, to: &target, at: point), "有插在原處")
        XCTAssertEqual(target.rawText, "第一句。\n\n補的。\n\n第二句。")
        XCTAssertNil(target.draftText)
        XCTAssertNil(target.polishedChunks, "跟口語稿對不上的塊不能沿用")
        XCTAssertEqual(target.durationSeconds, 90)
        XCTAssertNotNil(target.combinedAt)
        XCTAssertEqual(target.mergedRecordings?.map(\.id), [added.id])
    }

    func test兩邊都只有口語稿_找不到游標位置_接在最後面() {
        var target = Transcript(durationSeconds: 60, rawText: "全新的字")
        let added = Transcript(durationSeconds: 30, rawText: "補的。")
        let point = InsertionPoint(offset: 3, in: "原本是另一份完全不同的字")
        XCTAssertTrue(TranscriptionQueue.append(added, to: &target, at: point), "要講一聲")
        XCTAssertEqual(target.rawText, "全新的字\n\n補的。")
        XCTAssertNil(target.draftText)
    }

    // MARK: - 取消

    func test同意前錄的舊篇按了取消_回前景不再自動送() async throws {
        let old = Date().addingTimeInterval(-3 * 24 * 60 * 60)
        let asked = try saved(Transcript(createdAt: old, durationSeconds: 60, rawText: "點名。"))
        let queue = try makeQueue()
        queue.settings.grantAIConsent()
        FakeOpenAIServer.reply = .never
        let arrived = expectation(description: "送去整理了")
        FakeOpenAIServer.onRequest = { arrived.fulfill() }
        let run = Task { await queue.polishOnRequest(asked) }
        await fulfillment(of: [arrived], timeout: 10)
        XCTAssertTrue(queue.settings.isCoveredByAIConsent(asked.id), "沒取消的話要能續做")

        run.cancel()
        _ = await run.value
        XCTAssertFalse(queue.settings.isCoveredByAIConsent(asked.id))

        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: polished)
        let reopened = try makeQueue()
        reopened.refusedRecordings = try Set(PendingRecordings().list().map(\.id))
        await reopened.processPending()
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
        XCTAssertNil(try store.load(id: asked.id)?.draftText)
    }

    // MARK: - 升起來才算問過

    func test等動畫時離開那頁_不問也不記_回來照樣會問() throws {
        consent.resetAIConsent()
        let queue = try makeQueue()
        let id = UUID()
        let page = UUID()
        let editor = TranscriptionQueue.OpenEditor(token: page, save: {}, takeIn: { _, _ in .busy })
        queue.openEditor(editor, for: id)
        XCTAssertTrue(queue.canOfferConsent(for: id, onPage: page))
        queue.closeEditor(token: page, for: id)
        XCTAssertFalse(queue.canOfferConsent(for: id, onPage: page))
        XCTAssertFalse(queue.offeredConsent.contains(id))

        queue.openEditor(editor, for: id)
        XCTAssertTrue(queue.canOfferConsent(for: id, onPage: page))
        queue.offeredConsent.insert(id)
        XCTAssertFalse(queue.canOfferConsent(for: id, onPage: page), "真的升起過就不再問")
    }
}

// MARK: - 工具

private extension RawAppendTests {
    func saved(_ transcript: Transcript) throws -> Transcript {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        return transcript
    }

    /// 一個月後清理，原篇自己的錄音在不在要刪的名單裡。
    func doomedAfterMonth(_ transcript: Transcript) -> [UUID] {
        RetainedRecordings.idsToDelete(
            retainedIDs: [transcript.id],
            transcripts: [transcript],
            deletesOrphans: true,
            now: Date().addingTimeInterval(30 * 24 * 60 * 60),
            availableBytes: 50_000_000_000
        )
    }

    /// 同一個測試裡叫兩次，設定沿用同一份，等於重新開 App。
    func makeQueue() throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = ClaudeClient(session: URLSession(configuration: configuration))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        return TranscriptionQueue(
            polisher: Polisher(client: client, retryBaseDelaySeconds: 0.01, route: { .ownKey }),
            settings: AppSettings(defaults: defaults)
        )
    }
}
