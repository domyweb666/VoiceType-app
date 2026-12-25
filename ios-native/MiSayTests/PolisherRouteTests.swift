@testable import MiSay
import XCTest

/// `Polisher` 照 `AIRoute` 分流：自己的金鑰那條跟以前一樣，伺服器那條不看金鑰。只准在模擬器跑：會存假金鑰。
final class PolisherRouteTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let claudeReply = #"{"content":[{"type":"text","text":"稿"}],"stop_reason":"end_turn"}"#

    override func setUpWithError() throws {
        YuyinFixture.setUp()
        try keyStore.save("sk-test-假金鑰-分流用")
        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: claudeReply)
        FakeYuyinServer.reply("/v1/tidy", .http(status: 200, body: #"{"ok":true,"text":"好了"}"#))
    }

    override func tearDownWithError() throws {
        FakeOpenAIServer.reset()
        YuyinFixture.tearDown()
        try keyStore.delete()
    }

    func test沒選過就是自己的金鑰_只打Claude_點數不會送出去() async throws {
        let polisher = try YuyinFixture.polisher(route: .ownKey)
        let draft = try await YuyinFixture.polish("稿", with: polisher)
        XCTAssertEqual(draft, "稿")
        _ = try await polisher.rewrite(
            text: "稿",
            kind: .article,
            model: Polisher.writingModel,
            vocabulary: [],
            points: 3
        )
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
        XCTAssertEqual(FakeOpenAIServer.lastRequest?.url?.host(), "api.anthropic.com")
        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertNil(json["points"])
        XCTAssertNotNil(json["system"])
        XCTAssertEqual(FakeYuyinServer.receivedCount, 0)
    }

    func test走伺服器_沒有金鑰也能用_不打Claude() async throws {
        try APIKeyStore(.claude).delete()
        let polisher = try YuyinFixture.polisher()
        let draft = try await YuyinFixture.polish("稿", with: polisher)
        XCTAssertEqual(draft, "好了")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
        XCTAssertEqual(FakeYuyinServer.received("/v1/tidy").count, 1)
    }

    func test測試版預設自己的金鑰_正式版一律伺服器() throws {
        let defaults = try YuyinFixture.defaults()
        XCTAssertEqual(AIRoute.stored(in: defaults, isTestBuild: true), .ownKey)
        XCTAssertEqual(AIRoute.stored(in: defaults, isTestBuild: false), .server)
        AIRoute.server.store(in: defaults)
        XCTAssertEqual(AIRoute.stored(in: defaults, isTestBuild: true), .server)
    }
}

/// 六個功能的最短叫法，幾個測試檔共用。
extension YuyinFixture {
    static func polisher(route: AIRoute = .server) throws -> Polisher {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        return try Polisher(
            client: ClaudeClient(session: URLSession(configuration: configuration)),
            retryBaseDelaySeconds: 0.01,
            server: server(),
            route: { route }
        )
    }

    static func polish(_ text: String, with polisher: Polisher) async throws -> String {
        try await polisher.polish(
            rawText: text,
            model: Polisher.tidyModel,
            style: .heavy,
            vocabulary: []
        )
    }

    static func rewrite(_ text: String, with polisher: Polisher) async throws -> String {
        try await polisher.rewrite(
            text: text,
            kind: .article,
            model: Polisher.writingModel,
            vocabulary: []
        )
    }

    static func review(_ text: String, with polisher: Polisher) async throws -> ReviewResult {
        try await polisher.review(
            text: text,
            kind: .titles,
            model: Polisher.writingModel,
            vocabulary: []
        )
    }

    static func split(_ text: String, with polisher: Polisher) async throws -> TopicSplit {
        try await polisher.splitTopics(text: text, model: Polisher.writingModel, vocabulary: [])
    }

    static func shorten(_ text: String, with polisher: Polisher) async throws -> String {
        try await polisher.rewritePassage(
            PassageContext(text: text, before: "", after: ""),
            kind: .shorten,
            model: Polisher.writingModel,
            vocabulary: []
        )
    }
}
