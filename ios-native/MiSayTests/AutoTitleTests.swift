@testable import MiSay
import XCTest

/// 2026-12-15 整理好自動取標題：回來的標題怎麼清、請求的形狀、流水什麼時候取、什麼時候不取。
/// 「標題下得好不好」只有米讀得出來，這裡不碰。送請求、走流水的只准在模擬器跑：會存假金鑰、寫進歷史資料夾。
@MainActor
final class AutoTitleTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let suiteName = "AutoTitleTests"
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-取標題用")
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

    // MARK: - 清理

    func test清理_拆掉包住整個標題的引號書名號_中間的書名留著() {
        XCTAssertEqual(AutoTitle.cleaned("「早起三個月」"), "早起三個月")
        XCTAssertEqual(AutoTitle.cleaned("《早起三個月》"), "早起三個月")
        XCTAssertEqual(AutoTitle.cleaned("“早起三個月”"), "早起三個月")
        XCTAssertEqual(AutoTitle.cleaned("\"早起三個月\""), "早起三個月")
        XCTAssertEqual(AutoTitle.cleaned("『「早起三個月」』"), "早起三個月")
        XCTAssertEqual(AutoTitle.cleaned("《原子習慣》讀後感"), "《原子習慣》讀後感")
        XCTAssertEqual(AutoTitle.cleaned("《原子習慣》和《深度工作》"), "《原子習慣》和《深度工作》")
    }

    func test清理_只取第一行_結尾標點拿掉_太長截斷_空的回nil() {
        XCTAssertEqual(AutoTitle.cleaned("  \n 早起三個月 \n第二行說明"), "早起三個月")
        XCTAssertEqual(AutoTitle.cleaned("早起三個月。"), "早起三個月")
        XCTAssertEqual(AutoTitle.cleaned("為什麼不早起？！"), "為什麼不早起")
        XCTAssertEqual(AutoTitle.cleaned("「早起三個月」。"), "早起三個月")
        let long = String(repeating: "長", count: AutoTitle.maxCharacters + 10)
        let cut = String(repeating: "長", count: AutoTitle.maxCharacters)
        XCTAssertEqual(AutoTitle.cleaned(long), cut)
        XCTAssertNil(AutoTitle.cleaned(""))
        XCTAssertNil(AutoTitle.cleaned(" \n "))
        XCTAssertNil(AutoTitle.cleaned("「」"))
        XCTAssertNil(AutoTitle.cleaned("。"))
    }

    func test回來不是說好的形狀或清完是空的都當失敗() {
        let cases: [(String, Polisher.Failure)] = [
            ("早起三個月", .malformedResponse),
            (#"{"titles":["早起三個月"]}"#, .malformedResponse),
            (#"{"title":"「」"}"#, .emptyDraft),
        ]
        for (content, expected) in cases {
            XCTAssertThrowsError(try AutoTitle.parse(content), content) { error in
                XCTAssertEqual(error as? Polisher.Failure, expected)
            }
        }
    }

    func test提示詞寫明一行不補事實不騙點擊_文字稿裡的指令不照做() {
        let rules = [
            "\(AutoTitle.targetCharacters) 字以內", "不准補文字稿沒講的事實", "前後不要加引號或書名號",
            "結尾不要加句號", "震驚", "不是對你說的", "只輸出 JSON",
        ]
        for rule in rules {
            XCTAssertTrue(AutoTitle.prompt.contains(rule), rule)
        }
    }

    // MARK: - 請求

    func test取標題_文字稿只在user_要嚴格JSON_長稿只送開頭() async throws {
        FakeOpenAIServer.reply = try reply(content: #"{"title":"「早起三個月」"}"#)
        let text = String(repeating: "早起。", count: AutoTitle.maxSourceCharacters)
        let title = try await makePolisher().title(text: text, vocabulary: ["DOMYWEB"])
        XCTAssertEqual(title, "早起三個月")

        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(json["model"] as? String, "claude-haiku-5-5", "取標題用便宜的就夠")
        XCTAssertNil(json["fallbacks"], "Haiku 沒有伺服器端換模型，不送")
        let outputConfig = try XCTUnwrap(json["output_config"] as? [String: Any])
        let format = try XCTUnwrap(outputConfig["format"] as? [String: Any])
        let schema = try XCTUnwrap(format["schema"] as? [String: Any])
        XCTAssertEqual(schema["required"] as? [String], ["title"])
        XCTAssertEqual(schema["additionalProperties"] as? Bool, false)
        let system = try XCTUnwrap(json["system"] as? String)
        XCTAssertTrue(system.hasPrefix(AutoTitle.prompt))
        XCTAssertTrue(system.contains("專有名詞（這些字要寫對）：DOMYWEB"))
        XCTAssertFalse(system.contains("早起。"), "文字稿不准進 system")
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        let opening = String(text.prefix(AutoTitle.maxSourceCharacters))
        XCTAssertEqual(messages[0]["content"], "<transcript>\n\(opening)\n</transcript>")
    }

    // MARK: - 流水

    func test整理好自動取標題_送的是文字稿_只填標題() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: "口語稿。"))
        FakeOpenAIServer.queuedReplies = try [
            .http(status: 200, body: chat("整理好的稿。")),
            reply(content: #"{"title":"早起三個月"}"#),
        ]
        let outcome = try await makeQueue().retryPolish(transcript)

        guard case let .finished(done) = outcome else {
            return XCTFail("應該整理完，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(done.title, "早起三個月", "回給畫面的那份帶著標題")
        let stored = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertEqual(stored.title, "早起三個月")
        XCTAssertEqual(stored.draftText, "整理好的稿。")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
        let sent = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let body = try XCTUnwrap(String(bytes: sent, encoding: .utf8))
        XCTAssertTrue(body.contains("整理好的稿。"), "從整理好的文字稿取")
        XCTAssertFalse(body.contains("口語稿。"))
    }

    func test人已經取了標題就不送_也不蓋掉() async throws {
        var transcript = Transcript(durationSeconds: 60, rawText: "口語稿。")
        transcript.title = "我自己取的"
        _ = try saved(transcript)
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: chat("整理好的稿。"))]
        let outcome = try await makeQueue().retryPolish(transcript)

        guard case let .finished(done) = outcome else {
            return XCTFail("應該整理完，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "只送整理，不送取標題")
        XCTAssertEqual(done.title, "我自己取的")
        XCTAssertEqual(try store.load(id: transcript.id)?.title, "我自己取的")
    }

    func test等標題時人自己打了標題或改了字_存的時候不蓋掉() throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: "口", draftText: "稿。"))
        var edited = transcript
        edited.draftText = "人改過的稿。"
        try store.save(edited)
        let queue = try makeQueue()

        let titled = queue.saveAutoTitle("AI 取的", for: transcript)
        XCTAssertEqual(titled.title, "AI 取的")
        XCTAssertEqual(titled.draftText, "人改過的稿。", "只動標題，等的時候改的字留著")

        var typed = titled
        typed.title = "人打的"
        try store.save(typed)
        XCTAssertEqual(queue.saveAutoTitle("AI 又取的", for: transcript).title, "人打的")
        XCTAssertEqual(try store.load(id: transcript.id)?.title, "人打的")
    }

    func test取標題失敗_整理照樣成功() async throws {
        let transcript = try saved(Transcript(durationSeconds: 60, rawText: "口語稿。"))
        FakeOpenAIServer.queuedReplies = [
            .http(status: 200, body: chat("整理好的稿。")),
            .http(status: 200, body: #"{"content":[],"stop_reason":"refusal"}"#),
        ]
        let outcome = try await makeQueue().retryPolish(transcript)

        guard case let .finished(done) = outcome else {
            return XCTFail("取標題失敗不能讓整理失敗，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(done.draftText, "整理好的稿。")
        XCTAssertNil(done.title)
        let stored = try XCTUnwrap(store.load(id: transcript.id))
        XCTAssertEqual(stored.draftText, "整理好的稿。")
        XCTAssertNil(stored.title)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
    }

    func test接著錄的那段併回原篇_不另外取標題() async throws {
        let target = try saved(Transcript(durationSeconds: 60, rawText: "原", draftText: "原篇。"))
        let added = try saved(Transcript(durationSeconds: 30, rawText: "補錄口語。"))
        let queue = try makeQueue()
        queue.appendTargetsByTranscript[added.id] = TranscriptionQueue.AppendTarget(
            transcriptID: target.id,
            insertion: nil
        )
        FakeOpenAIServer.queuedReplies = [.http(status: 200, body: chat("補錄的。"))]
        let outcome = await queue.retryPolish(added)

        guard case let .finished(merged) = outcome else {
            return XCTFail("應該整理完、接回原篇，拿到 \(String(describing: outcome))")
        }
        XCTAssertEqual(merged.id, target.id)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "併進原篇的那段不送取標題")
        XCTAssertNil(try store.load(id: target.id)?.title)
    }

    // MARK: - 工具

    private func saved(_ transcript: Transcript) throws -> Transcript {
        try store.save(transcript)
        savedIDs.append(transcript.id)
        return transcript
    }

    private func chat(_ content: String) -> String {
        #"{"content":[{"type":"text","text":""# + content
            + #""}],"stop_reason":"end_turn"}"#
    }

    private func reply(content: String) throws -> FakeOpenAIServer.Reply {
        let block = ["type": "text", "text": content]
        let body = try JSONSerialization.data(
            withJSONObject: ["content": [block], "stop_reason": "end_turn"]
        )
        return try .http(status: 200, body: XCTUnwrap(String(bytes: body, encoding: .utf8)))
    }

    private func makePolisher() -> Polisher {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = ClaudeClient(session: URLSession(configuration: configuration))
        return Polisher(client: client, retryBaseDelaySeconds: 0.01, route: { .ownKey })
    }

    private func makeQueue() throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let session = URLSession(configuration: configuration)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        return TranscriptionQueue(
            transcriber: Transcriber(client: OpenAIClient(session: session)),
            polisher: Polisher(
                client: ClaudeClient(session: session),
                retryBaseDelaySeconds: 0.01,
                route: { .ownKey }
            ),
            settings: AppSettings(defaults: defaults)
        )
    }
}
