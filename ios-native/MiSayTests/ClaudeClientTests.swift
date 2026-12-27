@testable import MiSay
import XCTest

/// 2026-12-10 潤飾改接 Claude：金鑰驗證打哪裡、帶哪些標頭、HTTP 狀態與停下原因翻成哪種錯。只准在模擬器跑。
final class ClaudeClientTests: XCTestCase {
    private let keyStore = APIKeyStore(.claude)
    private let fakeKey = "sk-test-假金鑰-Claude用"

    override func setUpWithError() throws {
        try keyStore.save(fakeKey)
        AppSettings.shared.grantAIConsent()
        FakeOpenAIServer.reset()
    }

    override func tearDownWithError() throws {
        try keyStore.delete()
        AppSettings.shared.resetAIConsent()
        FakeOpenAIServer.reset()
    }

    func test驗證金鑰打模型清單帶Claude的標頭() async throws {
        FakeOpenAIServer.reply = .http(status: 200, body: #"{"data":[{"id":"claude-假模型"}]}"#)
        try await makeClient().verifyAPIKey()

        let request = try XCTUnwrap(FakeOpenAIServer.lastRequest)
        XCTAssertEqual(request.url?.host(), "api.anthropic.com")
        XCTAssertEqual(request.url?.path(), "/v1/models")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), fakeKey)
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "anthropic-version"),
            ClaudeClient.apiVersion
        )
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"), "Claude 不收 Bearer")
        XCTAssertNil(request.value(forHTTPHeaderField: "anthropic-beta"), "沒正文的請求不帶 beta")
    }

    func test驗證金鑰回來的形狀不對算看不懂() async throws {
        FakeOpenAIServer.reply = .http(status: 200, body: "{}")
        do {
            try await makeClient().verifyAPIKey()
            XCTFail("應該要拋錯")
        } catch let failure as OpenAIClient.Failure {
            XCTAssertEqual(failure, .malformedResponse)
        }
    }

    func test改寫請求帶被拒時換模型的beta標頭_取標題的Haiku不帶() async throws {
        let reply = #"{"content":[{"type":"text","text":"好了"}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
        let polisher = Polisher(
            client: makeClient(),
            retryBaseDelaySeconds: 0.01,
            route: { .ownKey }
        )
        _ = try await polisher.rewrite(
            text: "x",
            kind: .article,
            model: Polisher.writingModel,
            vocabulary: []
        )

        let request = try XCTUnwrap(FakeOpenAIServer.lastRequest)
        XCTAssertEqual(request.url?.path(), "/v1/messages")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "anthropic-beta"),
            ClaudeClient.fallbackBeta
        )

        let title = #"{"content":[{"type":"text","text":"{\"title\":\"早起\"}"}],"#
            + #""stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: title)
        _ = try await polisher.title(text: "x", vocabulary: [])
        let titleRequest = try XCTUnwrap(FakeOpenAIServer.lastRequest)
        XCTAssertNil(titleRequest.value(forHTTPHeaderField: "anthropic-beta"))
    }

    func test沒金鑰不送出去() async throws {
        try keyStore.delete()
        do {
            try await makeClient().verifyAPIKey()
            XCTFail("應該要拋錯")
        } catch let failure as OpenAIClient.Failure {
            XCTAssertEqual(failure, .missingAPIKey)
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    func testHTTP狀態照Anthropic的錯誤碼分堆() {
        XCTAssertEqual(ClaudeClient.failure(statusCode: 401), .invalidAPIKey(statusCode: 401))
        XCTAssertEqual(ClaudeClient.failure(statusCode: 403), .invalidAPIKey(statusCode: 403))
        XCTAssertEqual(ClaudeClient.failure(statusCode: 402), .quotaExhausted)
        XCTAssertEqual(ClaudeClient.failure(statusCode: 429), .rateLimited)
        XCTAssertEqual(ClaudeClient.failure(statusCode: 529), .serverError(statusCode: 529))
        XCTAssertEqual(ClaudeClient.failure(statusCode: 500), .serverError(statusCode: 500))
        XCTAssertEqual(ClaudeClient.failure(statusCode: 400), .rejected(statusCode: 400))
    }

    func test停下原因_拒答和截斷都不存() throws {
        let refused = #"{"content":[],"stop_reason":"refusal"}"#
        XCTAssertThrowsError(try Polisher.draft(from: Data(refused.utf8))) { error in
            XCTAssertEqual(error as? Polisher.Failure, .refused)
        }
        let cut = #"{"content":[{"type":"text","text":"半"}],"stop_reason":"max_tokens"}"#
        XCTAssertThrowsError(try Polisher.draft(from: Data(cut.utf8))) { error in
            XCTAssertEqual(error as? Polisher.Failure, .incomplete)
        }
        let mixed = #"{"content":[{"type":"thinking","thinking":""},"#
            + #"{"type":"text","text":"甲"},{"type":"text","text":"乙"}],"stop_reason":"end_turn"}"#
        XCTAssertEqual(try Polisher.draft(from: Data(mixed.utf8)), "甲乙")
    }

    private func makeClient() -> ClaudeClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        return ClaudeClient(session: URLSession(configuration: configuration))
    }
}
