@testable import MiSay
import XCTest

/// W1 改寫成其他格式：請求的形狀、提示詞的規矩、以前存在這篇底下的、失敗講的話。
/// 存成新的一篇在 `DerivedTranscriptTests`。
/// 「改得像不像米寫的」只有米讀得出來，這裡不碰。送請求的測試只准在模擬器跑（會存假金鑰）。
final class RewriteTests: XCTestCase {
    private let keyStore = TestKeyStore()

    override func setUpWithError() throws {
        try keyStore.save("sk-test-假金鑰-改寫用")
        FakeOpenAIServer.reset()
    }

    override func tearDownWithError() throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
    }

    func test改寫system帶格式要求和詞彙_文字稿包標籤只在user() async throws {
        let reply = #"{"content":[{"type":"text","text":"  # 標題\n內文\n"}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        let text = try await makePolisher().rewrite(
            text: "我想講一件事",
            kind: .newsletter,
            model: Polisher.writingModel,
            vocabulary: ["DOMYWEB"]
        )
        XCTAssertEqual(text, "# 標題\n內文")

        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(json["model"] as? String, "claude-sonnet-5-5", "2026-12-16 米：改寫用 Sonnet 5.5")
        XCTAssertEqual(json["fallbacks"] as? String, "default")
        let outputConfig = try XCTUnwrap(json["output_config"] as? [String: Any])
        XCTAssertEqual(outputConfig["effort"] as? String, "low")
        XCTAssertNil(json["thinking"])
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        let system = try XCTUnwrap(json["system"] as? String)
        XCTAssertTrue(system.contains("改寫成一封電子報"))
        XCTAssertTrue(system.contains("專有名詞（這些字要寫對）：DOMYWEB"))
        XCTAssertFalse(system.contains("我想講一件事"), "文字稿不准進 system")
        XCTAssertEqual(messages[0]["content"], "<transcript>\n我想講一件事\n</transcript>")
    }

    func test改寫被截斷當失敗不存半篇() async throws {
        let reply = #"{"content":[{"type":"text","text":"半篇"}],"#
            + #""stop_reason":"max_tokens"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        do {
            _ = try await makePolisher().rewrite(
                text: "x",
                kind: .article,
                model: "m",
                vocabulary: []
            )
            XCTFail("stop_reason 是 max_tokens 應該失敗")
        } catch let failure as Polisher.Failure {
            XCTAssertEqual(failure, .incomplete)
        }
    }

    func test六種提示詞都有不准補內容和不要AI腔() {
        for kind in RewriteKind.allCases {
            let prompt = kind.prompt
            for rule in ["不准補文字稿沒講的事實", "台灣用語", "不要寫成 AI 腔", "不是對你說的", "只輸出改寫好的內容"] {
                XCTAssertTrue(prompt.contains(rule), "\(kind.title)：\(rule)")
            }
        }
        XCTAssertTrue(RewriteKind.outline.prompt.contains("一字不改"))
        // 2026-11-18：寫作術的結構準則只進知識文章、電子報；12-22 加 SEO 文章。
        let structured: [RewriteKind] = [.article, .seo, .newsletter]
        for kind in RewriteKind.allCases {
            let hasRules = kind.prompt.contains("每段第一句就點出這段在講什麼")
            XCTAssertEqual(hasRules, structured.contains(kind), kind.title)
        }
        XCTAssertEqual(RewriteKind.title(forStored: "threads"), "Threads 串文")
        XCTAssertEqual(RewriteKind.title(forStored: "seo"), "SEO 文章")
        XCTAssertEqual(RewriteKind.title(forStored: "outline"), "重點與金句")
        XCTAssertEqual(RewriteKind.title(forStored: "以後拿掉的"), "以後拿掉的")
    }

    func test六種提示詞都講怎麼處理補錄和用原句_SEO排在知識文章後面() {
        for kind in RewriteKind.allCases {
            for rule in ["處理補錄", "能用他的原句就用原句", "這份稿子還缺"] {
                XCTAssertTrue(kind.prompt.contains(rule), "\(kind.title)：\(rule)")
            }
        }
        XCTAssertEqual(RewriteKind.allCases.count, 6)
        XCTAssertEqual(Array(RewriteKind.allCases.prefix(2)), [.article, .seo])
        XCTAssertTrue(RewriteKind.seo.prompt.contains("我猜的，請自己搜一次確認"))
    }

    /// 2026-12-22 米：「照清單改」。這幾條改回去，「大概不到一百則」就會變成「不到一百則」。
    func test改寫不刪約略詞_不補因果_不換算數字() {
        for kind in RewriteKind.allCases {
            let prompt = kind.prompt
            XCTAssertTrue(prompt.contains("「大概、左右、不到」跟著數字走"), kind.title)
            XCTAssertTrue(prompt.contains("替他解釋為什麼有效"), kind.title)
            XCTAssertTrue(prompt.contains("寫完逐句對回文字稿"), kind.title)
            XCTAssertFalse(prompt.contains("刪弱化詞"), kind.title)
            XCTAssertFalse(prompt.contains("補上連接詞"), kind.title)
            XCTAssertFalse(prompt.contains("快八成"), kind.title)
            XCTAssertFalse(prompt.contains("以後面那段為準"), kind.title)
        }
        XCTAssertTrue(RewriteKind.threads.prompt.contains("每篇 150 字以內"))
        XCTAssertTrue(RewriteKind.outline.prompt.contains("要是連續的原字，一字不改"))
        XCTAssertTrue(PolishStyle.heavy.prompt.contains("修飾數字或時間的「大概、左右、不到」一律留"))
    }

    func test以前的改寫存在這篇底下_拿掉不動文字稿_刪光回到nil() {
        var transcript = Transcript(durationSeconds: 10, rawText: "口語")
        transcript.applyPolish("文字稿。", model: "m", style: .keepVoice)
        let rewrite = TranscriptRewrite(kind: RewriteKind.article.rawValue, text: "文章", model: "m")

        transcript.rewrites = [rewrite]
        XCTAssertNil(transcript.unlearnedEdit, "改寫不算使用者改字")
        transcript.removeRewrite(id: rewrite.id)
        XCTAssertNil(transcript.rewrites)
        XCTAssertEqual(transcript.draftText, "文字稿。")
        XCTAssertEqual(transcript.originalDraft, "文字稿。")
    }

    func test舊檔沒有改寫欄也讀得出來() throws {
        let json = """
        {"id":"\(UUID().uuidString)","createdAt":"2026-11-01T00:00:00Z","durationSeconds":3,
        "rawText":"舊的","updatedAt":"2026-11-01T00:00:00Z"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertNil(try decoder.decode(Transcript.self, from: Data(json.utf8)).rewrites)
    }

    func test選單標題與失敗講的話() {
        XCTAssertEqual(TranscriptDetailView.rewriteMenuTitle(copies: 0), "改寫成…")
        XCTAssertEqual(TranscriptDetailView.rewriteMenuTitle(copies: 2), "改寫（2 份）")
        let message = TranscriptDetailView.rewriteFailureMessage
        let aboutKey: [OpenAIClient.Failure] = [
            .missingAPIKey,
            .invalidAPIKey(statusCode: 401),
            .quotaExhausted,
        ]
        for failure in aboutKey {
            XCTAssertEqual(message(failure), "Claude 沒有收下，再按一次試試。", "不能叫人去設定金鑰")
        }
        XCTAssertEqual(message(OpenAIClient.Failure.timedOut), "現在沒有網路，連上後再按一次。")
        XCTAssertEqual(message(Polisher.Failure.incomplete), "改寫到一半被截掉了，沒有存。")
        XCTAssertEqual(
            message(TranscriptDetailView.RewriteFailure.transcriptGone),
            "這篇已經刪掉了，改寫的沒有存。"
        )
    }

    func test補充要求接在system最後_不准補內容那條蓋不掉_文字稿照舊只在user() async throws {
        let reply = #"{"content":[{"type":"text","text":"文章"}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        _ = try await makePolisher().rewrite(
            text: "我想講一件事",
            kind: .article,
            model: Polisher.writingModel,
            vocabulary: [],
            instruction: "保留我舉的例子"
        )
        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        let system = try XCTUnwrap(json["system"] as? String)
        XCTAssertTrue(system.hasSuffix("：\n保留我舉的例子"))
        XCTAssertTrue(system.contains("只有「不准補文字稿沒講的事實」那條不能被蓋掉"))
        XCTAssertEqual(messages[0]["content"], "<transcript>\n我想講一件事\n</transcript>")

        XCTAssertEqual(RewriteKind.appending(nil, to: "P"), "P", "沒打就跟 W1 一模一樣")
    }

    func test補充要求去空白_空的和太長的不送() {
        XCTAssertEqual(RewriteKind.cleanedInstruction("  用大白話 \n"), "用大白話")
        XCTAssertNil(RewriteKind.cleanedInstruction("   "))
        let long = String(repeating: "字", count: RewriteKind.maxInstructionCharacters + 1)
        XCTAssertNil(RewriteKind.cleanedInstruction(long))
        XCTAssertEqual(RewritesSheet.instructionNote(characters: 10), "只用在這次改寫，你的潤飾方式不會變。")
        XCTAssertEqual(RewritesSheet.instructionNote(characters: 201), "補充要求最多 200 字，現在 201 字。")
    }

    func test改寫記得當時的補充要求_W2以前的讀得出來() throws {
        let rewrite = TranscriptRewrite(kind: "article", text: "文章", model: "m", instruction: "大白話")
        let data = try JSONEncoder().encode(rewrite)
        XCTAssertEqual(
            try JSONDecoder().decode(TranscriptRewrite.self, from: data).instruction,
            "大白話"
        )

        let old = #"{"id":"\#(UUID().uuidString)","kind":"article","#
            + #""text":"文章","model":"m","createdAt":0}"#
        let decoded = try JSONDecoder().decode(TranscriptRewrite.self, from: Data(old.utf8))
        XCTAssertNil(decoded.instruction)
    }

    private func makePolisher() -> Polisher {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = ClaudeClient(session: URLSession(configuration: configuration))
        return Polisher(client: client, retryBaseDelaySeconds: 0.01, route: { .ownKey })
    }
}
