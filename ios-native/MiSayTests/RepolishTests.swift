@testable import MiSay
import XCTest

/// 2026-12-09 米：當初用保留原聲整理的篇，在那一篇裡用改得好讀再整理一次。
/// 哪些篇有得換、換之前留不留版、流水送的是哪份字、失敗時文字稿動不動。
/// 流水那幾條只准在模擬器跑：會存金鑰、寫進歷史資料夾；每條自己清掉自己存的那一篇。
@MainActor
final class RepolishTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let fakeKey = "sk-test-假金鑰-再整理用"
    private let suiteName = "RepolishTests"
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        try keyStore.save(fakeKey)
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

    // MARK: - 哪些篇有得換

    func test保留原聲有更強的可換_改得好讀沒有() {
        XCTAssertEqual(PolishStyle.keepVoice.stronger, .heavy)
        XCTAssertNil(PolishStyle.heavy.stronger)
    }

    func test只有當初用保留原聲整理的篇有得換() {
        XCTAssertEqual(polished(style: .keepVoice).strongerPolishStyle, .heavy)
        XCTAssertNil(polished(style: .heavy).strongerPolishStyle)

        let unpolished = Transcript(durationSeconds: 10, rawText: "口語")
        XCTAssertNil(unpolished.strongerPolishStyle, "還沒有文字稿的篇走「整理這篇」")

        var legacy = polished(style: .keepVoice)
        legacy.polishStyle = nil
        XCTAssertNil(legacy.strongerPolishStyle, "沒記當初用哪一種的舊篇不出現")

        var emptied = polished(style: .keepVoice)
        emptied.draftText = "  \n"
        XCTAssertNil(emptied.strongerPolishStyle, "字刪光了沒有東西可以整理")

        XCTAssertNil(Transcript.blankDraft().strongerPolishStyle, "自己打的新文稿沒有潤飾方式")
    }

    // MARK: - 換之前留一版

    func test沒手改過的那份也留一版_不然舊的回不去() {
        var transcript = polished(style: .keepVoice, draft: "保留原聲的稿。")
        transcript.applyRepolish("改得好讀的稿。", model: "m2", style: .heavy)

        XCTAssertEqual(transcript.draftText, "改得好讀的稿。")
        XCTAssertEqual(transcript.originalDraft, "改得好讀的稿。")
        XCTAssertEqual(transcript.learnedDraft, "改得好讀的稿。", "AI 換的字不算人改的，不拿去認詞")
        XCTAssertEqual(transcript.polishStyle, "heavy")
        XCTAssertEqual(transcript.polishModel, "m2")
        XCTAssertEqual(transcript.versions?.map(\.text), ["保留原聲的稿。"])
        XCTAssertNil(transcript.strongerPolishStyle, "換過就沒有更強的了，選單不再出現")
    }

    func test手改過的那份留一版_已經留過同一份就不重複() {
        var transcript = polished(style: .keepVoice, draft: "保留原聲的稿。")
        transcript.draftText = "手改過的稿。"
        transcript.keepVersion()
        transcript.applyRepolish("改得好讀的稿。", model: "m", style: .heavy)
        XCTAssertEqual(transcript.versions?.map(\.text), ["手改過的稿。"])
    }

    // MARK: - 流水

    func test再整理送的是現在的文字稿_換好原本那份在版本裡() async throws {
        let transcript = polished(style: .keepVoice, draft: "保留原聲的稿。")
        try save(transcript)
        // 這頁手上的是舊的；存檔裡的字後來手改過、取了標題。
        var edited = transcript
        edited.draftText = "手改過的稿。"
        edited.title = "後來取的標題"
        try store.save(edited)

        FakeOpenAIServer.reply = .http(status: 200, body: chat("改得好讀的稿。"))
        let queue = try makeQueue()
        let outcome = await queue.repolish(transcript)

        guard case let .finished(updated) = outcome else {
            return XCTFail("應該整理完，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)
        let sent = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let body = try XCTUnwrap(String(bytes: sent, encoding: .utf8))
        XCTAssertTrue(body.contains("手改過的稿。"), "手改過的字當底，不從口語稿重來")
        XCTAssertFalse(body.contains("獨一無二的口語稿"))
        XCTAssertTrue(body.contains("改得好讀的編輯"), "用的是改得好讀那份提示詞")

        XCTAssertEqual(updated.draftText, "改得好讀的稿。")
        let stored = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertEqual(stored.draftText, "改得好讀的稿。")
        XCTAssertEqual(stored.polishStyle, "heavy")
        XCTAssertEqual(stored.versions?.map(\.text), ["手改過的稿。"])
        XCTAssertEqual(stored.title, "後來取的標題")
        XCTAssertEqual(stored.rawText, "獨一無二的口語稿", "口語稿不動")
        XCTAssertTrue(queue.inFlight.isEmpty)
        XCTAssertTrue(queue.retranscribing.isEmpty)
    }

    func test再整理失敗_文字稿一個字都不動() async throws {
        let transcript = polished(style: .keepVoice, draft: "保留原聲的稿。")
        try save(transcript)
        FakeOpenAIServer.reply = .http(status: 401, body: "")

        let outcome = try await makeQueue().repolish(transcript)

        guard case let .polishFailed(_, failure) = outcome else {
            return XCTFail("應該是整理失敗，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(failure, .invalidAPIKey(statusCode: 401))
        let stored = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertEqual(stored.draftText, "保留原聲的稿。")
        XCTAssertEqual(stored.polishStyle, "keepVoice")
        XCTAssertNil(stored.versions)
    }

    func test已經是改得好讀的篇不送() async throws {
        let transcript = polished(style: .heavy)
        try save(transcript)

        let outcome = try await makeQueue().repolish(transcript)

        XCTAssertNil(outcome)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    func test長稿切成幾塊就送幾次_接起來才換() async throws {
        let sentence = String(repeating: "字", count: 999) + "。"
        let transcript = polished(style: .keepVoice, draft: String(repeating: sentence, count: 3))
        try save(transcript)
        FakeOpenAIServer.queuedReplies = [
            .http(status: 200, body: chat("第一塊。")),
            .http(status: 200, body: chat("第二塊。")),
        ]

        let outcome = try await makeQueue().repolish(transcript)

        guard case let .finished(updated) = outcome else {
            return XCTFail("應該整理完，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
        XCTAssertEqual(updated.draftText, "第一塊。\n\n第二塊。")
    }

    // MARK: - 工具

    private func polished(style: PolishStyle, draft: String = "文字稿。") -> Transcript {
        var transcript = Transcript(durationSeconds: 10, rawText: "獨一無二的口語稿")
        transcript.applyPolish(draft, model: "m", style: style)
        return transcript
    }

    private func save(_ transcript: Transcript) throws {
        try store.save(transcript)
        savedIDs.append(transcript.id)
    }

    private func chat(_ content: String) -> String {
        #"{"content":[{"type":"text","text":""# + content
            + #""}],"stop_reason":"end_turn"}"#
    }

    private func makeQueue() throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let session = URLSession(configuration: configuration)
        let client = OpenAIClient(session: session)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.transcriptionEngine = .openAI
        return TranscriptionQueue(
            transcriber: Transcriber(client: client, retryBaseDelaySeconds: 0.01),
            polisher: Polisher(
                client: ClaudeClient(session: session),
                retryBaseDelaySeconds: 0.01,
                route: { .ownKey }
            ),
            settings: settings
        )
    }
}
