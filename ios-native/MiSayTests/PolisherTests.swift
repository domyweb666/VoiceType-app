@testable import MiSay
import XCTest

/// 片 D4：潤飾請求的形狀與回應。「像不像米講的」只有米讀得出來，這裡不碰。只准在模擬器跑。
final class PolisherTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let fakeKey = "sk-test-假金鑰-潤飾用"

    override func setUpWithError() throws {
        try keyStore.save(fakeKey)
        FakeOpenAIServer.reset()
    }

    override func tearDownWithError() throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
    }

    func test潤飾system與user分開送而且user只有這一篇() async throws {
        let reply = #"{"content":[{"type":"text","text":"  草稿\n"}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        let draft = try await makePolisher().polish(
            rawText: "呃就是我想說",
            model: Polisher.tidyModel,
            style: .heavy,
            vocabulary: ["DOMYWEB"]
        )
        XCTAssertEqual(draft, "草稿")

        let request = try XCTUnwrap(FakeOpenAIServer.lastRequest)
        XCTAssertEqual(request.url?.path(), Polisher.endpointPath)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), fakeKey)
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "anthropic-version"),
            ClaudeClient.apiVersion
        )
        XCTAssertEqual(json["model"] as? String, "claude-sonnet-5-5", "2026-12-20 米盲測選的")
        let outputConfig = try XCTUnwrap(json["output_config"] as? [String: Any])
        XCTAssertEqual(outputConfig["effort"] as? String, "low", "預設 medium 太慢，要明講")
        XCTAssertNil(outputConfig["format"], "潤飾回來的是純文字")
        XCTAssertNil(json["temperature"])
        XCTAssertNil(json["thinking"])
        XCTAssertEqual(json["fallbacks"] as? String, Polisher.fallbacks)
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "anthropic-beta"),
            ClaudeClient.fallbackBeta
        )
        let system = try XCTUnwrap(json["system"] as? String)
        XCTAssertTrue(system.hasPrefix("你是幫人把口述稿改得好讀的編輯。"))
        XCTAssertTrue(system.contains("專有名詞（這些字要寫對）：DOMYWEB"))
        XCTAssertFalse(system.contains("呃就是我想說"), "口語稿不進 system")
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0]["role"], "user")
        XCTAssertEqual(messages[0]["content"], "<transcript>\n呃就是我想說\n</transcript>")
    }

    func test潤飾沒有正常結束當失敗不存半篇() async throws {
        let reply = #"{"content":[{"type":"text","text":"半篇"}],"#
            + #""stop_reason":"max_tokens"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        do {
            _ = try await makePolisher().polish(
                rawText: "很長的口語稿",
                model: Polisher.tidyModel,
                style: .keepVoice,
                vocabulary: []
            )
            XCTFail("stop_reason 是 max_tokens 應該失敗")
        } catch let failure as Polisher.Failure {
            XCTAssertEqual(failure, .incomplete)
        }
    }

    func test潤飾改得好讀那版照寫作術的編輯準則而且不准補內容() {
        let prompt = PolishStyle.heavy.prompt
        let rules = [
            "一、刪字", "二、像對著一個人講話", "三、邏輯接得上", "四、版面",
            "刪弱化詞", "名詞化的動詞改回動詞", "補上連接詞", "把講主題的那句移到段首",
            "補逐字稿沒講的事實", "加標題、小標、條列", "只輸出改好的正文",
        ]
        for rule in rules {
            XCTAssertTrue(prompt.contains(rule), rule)
        }
        XCTAssertEqual(PolishStyle.heavy.title, "改得好讀")
        XCTAssertEqual(PolishStyle.heavy.rawValue, "heavy", "舊篇存的是 heavy，不能改")
        XCTAssertEqual(
            PolishStyle.heavy.userContent(rawText: "口語"),
            "<transcript>\n口語\n</transcript>"
        )
        XCTAssertEqual(Polisher.systemContent(prompt: "P", vocabulary: []), "P")
    }

    func test潤飾兩版都照手機閱讀分段而且長短交錯() {
        let rules = ["一段一到三句", "最多一百字", "自己成一段", "長段短段交錯", "段落之間空一行", "「隻要」改「只要」"]
        for style in PolishStyle.allCases {
            for rule in rules {
                XCTAssertTrue(style.prompt.contains(rule), "\(style.title)：\(rule)")
            }
            XCTAssertFalse(style.prompt.contains("三到五句"), style.title)
        }
    }

    func test潤飾保留原聲那版有米的刀法而且口語稿包在標籤裡送() async throws {
        let prompt = PolishStyle.keepVoice.prompt
        let rules = ["只留最後一次", "句首接話用的「那」「然後」拿掉", "句首用來解釋的留著", "只輸出整理後的正文"]
        for rule in rules {
            XCTAssertTrue(prompt.contains(rule), rule)
        }
        XCTAssertEqual(PolishStyle.defaultStyle, .heavy)
        XCTAssertEqual(PolishStyle.existingUserStyle, .keepVoice)

        let reply = #"{"content":[{"type":"text","text":"草稿"}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        _ = try await makePolisher().polish(
            rawText: "那我就是想說",
            model: Polisher.tidyModel,
            style: .keepVoice,
            vocabulary: []
        )
        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertTrue(try XCTUnwrap(json["system"] as? String).hasPrefix("你是逐字稿編輯。"))
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        XCTAssertEqual(messages[0]["content"], "<transcript>\n那我就是想說\n</transcript>")
    }

    func test潤飾詳情那行講得出潤飾方式而且舊的篇照舊() {
        XCTAssertEqual(
            TranscriptDetailView.polishNote(model: "m", style: "keepVoice"),
            "潤飾：保留原聲・m"
        )
        XCTAssertEqual(TranscriptDetailView.polishNote(model: "m", style: nil), "潤飾模型：m")
        XCTAssertEqual(TranscriptDetailView.polishNote(model: "m", style: "retired"), "潤飾模型：m")
    }

    func test潤飾暫時錯誤會重試金鑰錯不重試() async throws {
        let reply = #"{"content":[{"type":"text","text":"好了"}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.queuedReplies = [
            .http(status: 503, body: ""),
            .http(status: 200, body: reply),
        ]
        let draft = try await makePolisher().polish(
            rawText: "x",
            model: Polisher.tidyModel,
            style: .heavy,
            vocabulary: []
        )
        XCTAssertEqual(draft, "好了")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)

        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 401, body: "")
        do {
            _ = try await polishShort()
            XCTFail("應該要拋錯")
        } catch let failure as OpenAIClient.Failure {
            XCTAssertEqual(failure, .invalidAPIKey(statusCode: 401))
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)
    }

    func test潤飾回來是空的算失敗() async throws {
        let blank = #"{"content":[{"type":"text","text":" "}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: blank)
        do {
            _ = try await polishShort()
            XCTFail("應該要拋錯")
        } catch let failure as Polisher.Failure {
            XCTAssertEqual(failure, .emptyDraft)
        }
    }

    private func polishShort() async throws -> String {
        try await makePolisher().polish(rawText: "x", model: "m", style: .heavy, vocabulary: [])
    }

    private func makePolisher() -> Polisher {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = ClaudeClient(session: URLSession(configuration: configuration))
        return Polisher(client: client, retryBaseDelaySeconds: 0.01, route: { .ownKey })
    }
}
