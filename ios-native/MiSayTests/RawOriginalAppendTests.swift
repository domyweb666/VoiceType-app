@testable import MiSay
import XCTest

/// 2026-12-20 原篇只有口語稿、補錄那段已經整理好：只接口語稿，再整篇整理。
/// 以前會變成「沒整理的原文＋整理好的補錄」，之後不能再整理，原篇的錄音 7 天後也被清掉。
/// 只准在模擬器跑：會存假金鑰、寫進歷史資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class RawOriginalAppendTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let suiteName = "RawOriginalAppendTests"
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-原篇用")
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

    func test補錄整理好才接回_整篇再整理一次_兩段口語稿都送() async throws {
        let target = try savedOriginal()
        let added = try saved(Transcript(durationSeconds: 30, rawText: "補錄。"))
        let queue = try makeQueue(appending: added, to: target)
        FakeOpenAIServer.queuedReplies = [
            .http(status: 200, body: chat("補錄稿。")),
            .http(status: 200, body: chat("整篇稿。")),
        ]

        guard case let .finished(done) = await queue.retryPolish(added) else {
            return XCTFail("應該整篇整理完")
        }

        XCTAssertEqual(done.id, target.id)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2, "補錄一次、整篇一次")
        let sent = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let body = try XCTUnwrap(String(bytes: sent, encoding: .utf8))
        XCTAssertTrue(body.contains("原本的。"))
        XCTAssertTrue(body.contains("補錄。"))
        let stored = try XCTUnwrap(store.load(id: target.id))
        XCTAssertEqual(stored.rawText, "原本的。\n\n補錄。")
        XCTAssertEqual(stored.draftText, "整篇稿。")
        XCTAssertEqual(stored.mergedRecordings?.map(\.id), [added.id])
        XCTAssertNil(try store.load(id: added.id))
        XCTAssertTrue(queue.retranscribing.isEmpty, "那頁要解鎖")
        XCTAssertTrue(queue.inFlight.isEmpty)
    }

    func test整篇整理失敗_停在口語稿_字都在_錄音不清_還能再整理() async throws {
        let target = try savedOriginal()
        let added = try saved(Transcript(durationSeconds: 30, rawText: "補錄。"))
        let queue = try makeQueue(appending: added, to: target)
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: chat("補錄稿。"))]
        FakeOpenAIServer.reply = .http(status: 401, body: "")

        guard case let .polishFailed(kept, _) = await queue.retryPolish(added) else {
            return XCTFail("整篇那次應該失敗")
        }
        XCTAssertEqual(kept.id, target.id)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
        let stored = try XCTUnwrap(store.load(id: target.id))
        XCTAssertEqual(stored.rawText, "原本的。\n\n補錄。")
        XCTAssertNil(stored.draftText)
        XCTAssertNil(stored.originalDraft)
        XCTAssertEqual(doomedAfterMonth(stored), [])
        XCTAssertTrue(queue.retranscribing.isEmpty)

        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: chat("整篇稿。"))
        guard case .finished = await queue.polishOnRequest(stored) else {
            return XCTFail("「整理這篇」要還能用")
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)
        XCTAssertEqual(try store.load(id: target.id)?.draftText, "整篇稿。")
    }

    func test接回去之前收回同意_整篇不送_停在口語稿() async throws {
        let target = try savedOriginal()
        let added = try saved(polishedPiece())
        AppSettings.shared.declineAIConsent()
        let queue = try makeQueue(appending: added, to: target)

        guard case let .awaitingConsent(kept) = await queue.finishPolished(added) else {
            return XCTFail("沒同意就停在口語稿")
        }
        XCTAssertEqual(kept.id, target.id)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
        let stored = try XCTUnwrap(store.load(id: target.id))
        XCTAssertEqual(stored.rawText, "原本的。\n\n補錄。")
        XCTAssertNil(stored.draftText)
    }

    func test游標處插進整理好的補錄_插在口語稿_文字稿還是空的() {
        let text = "第一句。第二句。"
        var target = Transcript(durationSeconds: 60, rawText: text, polishedChunks: ["甲"])
        let point = InsertionPoint(offset: 4, in: text)
        XCTAssertFalse(TranscriptionQueue.append(polishedPiece(), to: &target, at: point))
        XCTAssertEqual(target.rawText, "第一句。\n\n補錄。\n\n第二句。")
        XCTAssertNil(target.draftText)
        XCTAssertNil(target.polishedChunks)
        XCTAssertNil(target.versions, "沒手改過的不用留")
    }

    func test補錄那段手改過的字_留成一版() {
        var target = Transcript(durationSeconds: 60, rawText: "原本的。")
        var added = polishedPiece()
        added.draftText = "人改過的補錄。"
        XCTAssertFalse(TranscriptionQueue.append(added, to: &target, at: nil))
        XCTAssertNil(target.draftText)
        XCTAssertEqual(target.rawText, "原本的。\n\n補錄。")
        XCTAssertEqual(target.versions?.map(\.text), ["人改過的補錄。"])
    }
}

// MARK: - 工具

private extension RawOriginalAppendTests {
    /// 有標題，整理完不會再多送一次取標題。
    func savedOriginal() throws -> Transcript {
        var original = Transcript(durationSeconds: 60, rawText: "原本的。")
        original.title = "標題"
        return try saved(original)
    }

    func polishedPiece() -> Transcript {
        var piece = Transcript(durationSeconds: 30, rawText: "補錄。")
        piece.applyPolish("補錄稿。", model: "m", style: .keepVoice)
        return piece
    }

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

    func chat(_ content: String) -> String {
        #"{"content":[{"type":"text","text":""# + content
            + #""}],"stop_reason":"end_turn"}"#
    }

    func makeQueue(
        appending added: Transcript,
        to target: Transcript
    ) throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = ClaudeClient(session: URLSession(configuration: configuration))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let queue = TranscriptionQueue(
            polisher: Polisher(client: client, retryBaseDelaySeconds: 0.01, route: { .ownKey }),
            settings: AppSettings(defaults: defaults)
        )
        queue.appendTargetsByTranscript[added.id] = .init(transcriptID: target.id, insertion: nil)
        return queue
    }
}
