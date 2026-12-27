@testable import MiSay
import XCTest

/// W4 改一段：切出選的那段與前後文、換上時找得回原本那段、請求的形狀、提示詞的規矩。
/// 送請求的測試只准在模擬器跑（會存假金鑰）。
final class PassageRewriteTests: XCTestCase {
    private let keyStore = TestKeyStore()

    override func setUpWithError() throws {
        try keyStore.save("sk-test-假金鑰-改一段用")
        FakeOpenAIServer.reset()
    }

    override func tearDownWithError() throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
    }

    func test切出選的那段和前後文_超出範圍回nil() throws {
        let passage = try XCTUnwrap(PassageContext(in: "前面。中間這段。後面。", offset: 3, length: 5))
        XCTAssertEqual(passage, PassageContext(text: "中間這段。", before: "前面。", after: "後面。"))

        XCTAssertNil(PassageContext(in: "短", offset: 0, length: 2))
        XCTAssertNil(PassageContext(in: "短", offset: 0, length: 0))
        XCTAssertNil(PassageContext(in: "短", offset: -1, length: 1))
    }

    func test前後文只帶一小段() throws {
        let long = String(repeating: "前", count: 1000) + "這段" + String(repeating: "後", count: 1000)
        let passage = try XCTUnwrap(PassageContext(in: long, offset: 1000, length: 2))
        XCTAssertEqual(passage.text, "這段")
        XCTAssertEqual(passage.before.count, PassageRewriteKind.contextCharacters)
        XCTAssertEqual(passage.after.count, PassageRewriteKind.contextCharacters)
    }

    func test換上_位置對得上換那裡_被移動過找得到_找不到不換() {
        XCTAssertEqual(
            PassageContext.replacing("舊的", at: 2, with: "新的", in: "開頭舊的結尾"),
            "開頭新的結尾"
        )
        // 等的時候前面多打了字，位置往後移了：照原本那段找。
        XCTAssertEqual(
            PassageContext.replacing("舊的", at: 2, with: "新的", in: "我加了開頭舊的結尾"),
            "我加了開頭新的結尾"
        )
        XCTAssertNil(PassageContext.replacing("舊的", at: 2, with: "新的", in: "整段都改掉了"))
    }

    func test改一段只送那段和前後文_都在user() async throws {
        let reply = #"{"content":[{"type":"text","text":"短一點的。\n"}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        let passage = PassageContext(text: "很長很長的這段", before: "前文", after: "後文")
        let result = try await makePolisher().rewritePassage(
            passage,
            kind: .shorten,
            model: Polisher.writingModel,
            vocabulary: []
        )
        XCTAssertEqual(result, "短一點的。")

        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        let system = try XCTUnwrap(json["system"] as? String)
        XCTAssertTrue(system.contains("縮短到大約一半"))
        XCTAssertFalse(system.contains("很長很長的這段"), "選的字不准進 system")
        XCTAssertEqual(
            messages[0]["content"],
            "<before>\n前文\n</before>\n<passage>\n很長很長的這段\n</passage>\n<after>\n後文\n</after>"
        )
    }

    func test自己講怎麼改_要求接在system最後_不准補內容那條蓋不掉() async throws {
        let reply = #"{"content":[{"type":"text","text":"改好了。"}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        _ = try await makePolisher().rewritePassage(
            PassageContext(text: "這段", before: "", after: ""),
            kind: .custom,
            model: Polisher.writingModel,
            vocabulary: ["DOMYWEB"],
            instruction: "先講結論"
        )
        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        let system = try XCTUnwrap(json["system"] as? String)
        XCTAssertTrue(system.hasSuffix("：\n先講結論"))
        XCTAssertTrue(system.contains("只有「不准補文字稿沒講的事實」那條不能被蓋掉"))
        XCTAssertFalse(system.contains("這段\n</passage>"), "選的字不准進 system")
        XCTAssertEqual(PassageRewriteKind.custom.menuTitle, "自己講怎麼改…")
        XCTAssertEqual(PassageRewriteKind.shorten.menuTitle, "縮短")
    }

    func test改一段的請求_沒選到字不開_太長只講原因不送() throws {
        XCTAssertNil(PassagePreviewSheet.Request(kind: .shorten, in: "  字", offset: 0, length: 2))
        XCTAssertNil(PassagePreviewSheet.Request(kind: .shorten, in: "字", offset: 0, length: 0))

        let limit = PassageRewriteKind.maxPassageCharacters
        let long = String(repeating: "字", count: limit + 1)
        let tooLong = try XCTUnwrap(
            PassagePreviewSheet.Request(kind: .custom, in: long, offset: 0, length: limit + 1)
        )
        XCTAssertTrue(tooLong.isTooLong)
        XCTAssertEqual(tooLong.failure, PassagePreviewSheet.Request.tooLongNote)

        var request = try XCTUnwrap(
            PassagePreviewSheet.Request(kind: .custom, in: "前面這段", offset: 2, length: 2)
        )
        XCTAssertEqual(request.original, "這段")
        XCTAssertNil(request.failure)
        request.begin()
        XCTAssertTrue(request.isRunning)
        request.finish(result: "改好的")
        XCTAssertEqual(request.result, "改好的")
        request.finish(failure: "沒成功")
        XCTAssertNil(request.result)
        XCTAssertFalse(request.isRunning)
    }

    func test每種提示詞都只輸出那一段_講清楚不准加新事實() {
        for kind in PassageRewriteKind.allCases {
            let prompt = kind.prompt
            for rule in ["只輸出改好的那一段", "不准補文字稿沒講的事實", "不要寫成 AI 腔"] {
                XCTAssertTrue(prompt.contains(rule), "\(kind.title)：\(rule)")
            }
            XCTAssertFalse(prompt.contains("這份稿子還缺"), "\(kind.title)：那一行會被換進正文")
        }
        let expand = PassageRewriteKind.expand.prompt
        XCTAssertTrue(expand.contains("不准加新的事實"))
        XCTAssertTrue(expand.contains("把前後文講過、這段省略的部分補回來"))
        XCTAssertTrue(expand.contains("不要替他解釋為什麼"))
        XCTAssertFalse(expand.contains("推理步驟"))
    }

    private func makePolisher() -> Polisher {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = ClaudeClient(session: URLSession(configuration: configuration))
        return Polisher(client: client, retryBaseDelaySeconds: 0.01, route: { .ownKey })
    }
}
