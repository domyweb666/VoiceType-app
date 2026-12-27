@testable import MiSay
import XCTest

/// 2026-12-20 米：「不要綁具體模型，而是綁類別」。測挑哪一版、多久問一次、那一版不能用時怎麼換。
/// 只准在模擬器跑。
final class ModelCatalogTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let suiteName = "ModelCatalogTests"
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let goodReply = #"{"content":[{"type":"text","text":"好了"}],"stop_reason":"end_turn"}"#

    override func setUpWithError() throws {
        try keyStore.save("sk-test-假金鑰-模型清單用")
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    override func tearDownWithError() throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    func test還沒問過清單就用內建那版() throws {
        let catalog = try makeCatalog()
        XCTAssertEqual(catalog.current(.sonnet), "claude-sonnet-5-5")
        XCTAssertEqual(catalog.current(.haiku), "claude-haiku-5-5")
    }

    func test模型名認得出哪一系() {
        XCTAssertEqual(ClaudeModelFamily(modelID: "claude-sonnet-7"), .sonnet)
        XCTAssertEqual(ClaudeModelFamily(modelID: "claude-haiku-4-5-20251001"), .haiku)
        XCTAssertNil(ClaudeModelFamily(modelID: "claude-opus-5-5"))
        XCTAssertNil(ClaudeModelFamily(modelID: "m"))
    }

    func test每一系挑最新的_要退役和缺功能的不挑() async throws {
        FakeOpenAIServer.reply = list([
            model("claude-opus-9", line: "opus"),
            model("claude-sonnet-8", line: "sonnet", structuredOutputs: false),
            model("claude-sonnet-7", line: "sonnet", lifecycle: "deprecated"),
            model("claude-sonnet-6", line: "sonnet"),
            model("claude-sonnet-5-5", line: "sonnet"),
            model("claude-haiku-6", line: "haiku", low: false),
            model("claude-haiku-5-5", line: "haiku"),
        ])
        let catalog = try makeCatalog()
        await catalog.refreshIfDue(client: makeClient(), now: start)
        XCTAssertEqual(catalog.current(.sonnet), "claude-sonnet-6")
        XCTAssertEqual(catalog.current(.haiku), "claude-haiku-5-5")
    }

    func test三個月才問一次() async throws {
        FakeOpenAIServer.reply = list([model("claude-sonnet-6", line: "sonnet")])
        let catalog = try makeCatalog()
        await catalog.refreshIfDue(client: makeClient(), now: start)
        await catalog.refreshIfDue(client: makeClient(), now: after(days: 1))
        await catalog.refreshIfDue(client: makeClient(), now: after(days: 89))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)
        await catalog.refreshIfDue(client: makeClient(), now: after(days: 90))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
    }

    func test問不到清單照舊用手上那版_隔天才再問() async throws {
        let catalog = try makeCatalog()
        FakeOpenAIServer.reply = list([model("claude-sonnet-6", line: "sonnet")])
        await catalog.refreshIfDue(client: makeClient(), now: start)
        FakeOpenAIServer.reply = .http(status: 500, body: "")
        await catalog.refreshIfDue(client: makeClient(), now: after(days: 90))
        await catalog.refreshIfDue(client: makeClient(), now: after(days: 90))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2, "沒問到也不是每次打開都問")
        XCTAssertEqual(catalog.current(.sonnet), "claude-sonnet-6")
        await catalog.refreshIfDue(client: makeClient(), now: after(days: 91))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 3)
    }

    func test手機時間往回調過也會再問() async throws {
        FakeOpenAIServer.reply = list([model("claude-sonnet-6", line: "sonnet")])
        let catalog = try makeCatalog()
        await catalog.refreshIfDue(client: makeClient(), now: after(days: 30))
        await catalog.refreshIfDue(client: makeClient(), now: start)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
    }

    func test那一版退役了就換最新的再送_之後記得() async throws {
        FakeOpenAIServer.queuedReplies = [
            .http(status: 404, body: ""),
            list([model("claude-sonnet-6", line: "sonnet")]),
            .http(status: 200, body: goodReply),
        ]
        let catalog = try makeCatalog()
        let draft = try await polish(with: catalog, model: "claude-sonnet-5-5")
        XCTAssertEqual(draft, "好了")
        XCTAssertEqual(try sentModel(), "claude-sonnet-6")
        XCTAssertEqual(catalog.current(.sonnet), "claude-sonnet-6")
        XCTAssertEqual(catalog.usable("claude-sonnet-5-5"), "claude-sonnet-6")

        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: goodReply)
        _ = try await polish(with: catalog, model: "claude-sonnet-5-5")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "長稿後面的塊不再撞一次退役的")
        XCTAssertEqual(try sentModel(), "claude-sonnet-6")
    }

    func test新版不收我們的請求就退回測過的那版_下次問清單再給機會() async throws {
        let models = list([
            model("claude-sonnet-6", line: "sonnet"),
            model("claude-sonnet-5-5", line: "sonnet"),
        ])
        let catalog = try makeCatalog()
        FakeOpenAIServer.reply = models
        await catalog.refreshIfDue(client: makeClient(), now: start)
        FakeOpenAIServer.queuedReplies = [
            .http(status: 400, body: ""),
            models,
            .http(status: 200, body: goodReply),
        ]
        _ = try await polish(with: catalog, model: catalog.current(.sonnet))
        XCTAssertEqual(try sentModel(), "claude-sonnet-5-5")

        await catalog.refreshIfDue(client: makeClient(), now: after(days: 1))
        XCTAssertEqual(catalog.current(.sonnet), "claude-sonnet-5-5")
        await catalog.refreshIfDue(client: makeClient(), now: after(days: 90))
        XCTAssertEqual(catalog.current(.sonnet), "claude-sonnet-6")
    }

    func test測過的那版說請求有問題就不換_照原本的錯講() async throws {
        FakeOpenAIServer.reply = .http(status: 400, body: "")
        let catalog = try makeCatalog()
        do {
            _ = try await polish(with: catalog, model: "claude-sonnet-5-5")
            XCTFail("應該要拋錯")
        } catch let failure as OpenAIClient.Failure {
            XCTAssertEqual(failure, .rejected(statusCode: 400))
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)
    }

    func test換過去也被拒就不記_金鑰錯不換() async throws {
        let catalog = try makeCatalog()
        FakeOpenAIServer.queuedReplies = [
            .http(status: 404, body: ""),
            list([model("claude-sonnet-6", line: "sonnet")]),
            .http(status: 400, body: ""),
        ]
        do {
            _ = try await polish(with: catalog, model: "claude-sonnet-5-5")
            XCTFail("應該要拋錯")
        } catch let failure as OpenAIClient.Failure {
            XCTAssertEqual(failure, .rejected(statusCode: 404))
        }
        XCTAssertEqual(catalog.current(.sonnet), "claude-sonnet-5-5")

        let others = await catalog.replacements(
            for: "claude-sonnet-6",
            after: .invalidAPIKey(statusCode: 401),
            client: makeClient()
        )
        XCTAssertEqual(others, [])
    }

    // MARK: - 小工具

    private func after(days: Double) -> Date {
        start.addingTimeInterval(days * 24 * 60 * 60)
    }

    private func polish(with catalog: ModelCatalog, model: String) async throws -> String {
        let polisher = Polisher(
            client: makeClient(),
            retryBaseDelaySeconds: 0.01,
            catalog: catalog,
            route: { .ownKey }
        )
        return try await polisher.polish(
            rawText: "x",
            model: model,
            style: .heavy,
            vocabulary: []
        )
    }

    private func sentModel() throws -> String? {
        let body = try XCTUnwrap(FakeOpenAIServer.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        return json["model"] as? String
    }

    private func model(
        _ id: String,
        line: String,
        lifecycle: String = "active",
        low: Bool = true,
        structuredOutputs: Bool = true
    ) -> String {
        let capabilities = #"{"effort":{"low":{"supported":\#(low)}},"#
            + #""structured_outputs":{"supported":\#(structuredOutputs)}}"#
        return #"{"id":"\#(id)","line":"\#(line)","lifecycle":"\#(lifecycle)","#
            + #""capabilities":\#(capabilities)}"#
    }

    private func list(_ models: [String]) -> FakeOpenAIServer.Reply {
        .http(status: 200, body: #"{"data":["# + models.joined(separator: ",") + "]}")
    }

    private func makeCatalog() throws -> ModelCatalog {
        try ModelCatalog(defaults: XCTUnwrap(UserDefaults(suiteName: suiteName)))
    }

    private func makeClient() -> ClaudeClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        return ClaudeClient(session: URLSession(configuration: configuration))
    }
}
