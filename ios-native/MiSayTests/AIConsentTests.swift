@testable import MiSay
import XCTest

/// 2026-12-20 同意（審核指南 5.1.2(i)）：沒同意，帶文字的請求一個都不准出去。
/// 流水那一半在 `AIConsentQueueTests`。只准在模擬器跑：會存假金鑰、改 App 的同意設定，測完清掉。
@MainActor
final class AIConsentTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let settings = AppSettings.shared
    private let suiteName = "AIConsentTests"
    private var textFailure: OpenAIClient.Failure?
    private let reply = #"{"content":[{"type":"text","text":"稿。"}],"stop_reason":"end_turn"}"#

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-同意用")
        settings.resetAIConsent()
        FakeOpenAIServer.reset()
        FakeOpenAIServer.reply = .http(status: 200, body: reply)
    }

    override func tearDown() async throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    // MARK: - 設定

    func test升級上來的人是還沒問_認不得的值也是_改了重開還在() throws {
        let defaults = try makeDefaults()
        defaults.set(true, forKey: "hasSeenCostNotice")
        XCTAssertEqual(AppSettings(defaults: defaults).aiConsent, .notAsked)
        defaults.set("不認得", forKey: AIConsent.defaultsKey)
        XCTAssertEqual(AppSettings(defaults: defaults).aiConsent, .notAsked)

        AppSettings(defaults: defaults).grantAIConsent()
        let granted = AppSettings(defaults: defaults)
        XCTAssertEqual(granted.aiConsent, .granted)
        XCTAssertNotNil(granted.aiConsentGrantedAt)
        granted.declineAIConsent()
        XCTAssertEqual(AppSettings(defaults: defaults).aiConsent, .declined)
        XCTAssertNil(AppSettings(defaults: defaults).aiConsentGrantedAt)
    }

    // MARK: - 最底層那道門

    func test還沒問或不同意_每一種帶文字的請求都送不出去() async {
        for isDeclined in [false, true] {
            if isDeclined {
                settings.declineAIConsent()
            }
            let polisher = makePolisher()
            await assertBlocked { _ = try await polisher.title(text: "稿", vocabulary: []) }
            await assertBlocked {
                _ = try await polisher.polish(
                    rawText: "稿",
                    model: Polisher.tidyModel,
                    style: .heavy,
                    vocabulary: []
                )
            }
            await assertBlocked {
                _ = try await polisher.rewrite(
                    text: "稿",
                    kind: .article,
                    model: Polisher.writingModel,
                    vocabulary: []
                )
            }
            await assertBlocked {
                _ = try await polisher.splitTopics(
                    text: "稿",
                    model: Polisher.writingModel,
                    vocabulary: []
                )
            }
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    func test以後新加的請求預設也擋_不帶正文的也一樣() async {
        let client = makeClient()
        await assertBlocked {
            _ = try await client.send(
                path: "/v1/以後新加的",
                method: "GET",
                body: nil,
                contentType: nil,
                timeoutSeconds: 5
            )
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    func test沒同意_驗證金鑰和模型清單照常() async throws {
        FakeOpenAIServer.reply = .http(status: 200, body: #"{"data":[]}"#)
        try await makeClient().verifyAPIKey()
        _ = try await makeClient().listModels()
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
    }

    func test手機裡沒有金鑰也要問_自己的金鑰那條照舊講沒金鑰() async throws {
        try APIKeyStore(.claude).delete()
        XCTAssertTrue(AIConsentRequest.isNeeded, "走芋音伺服器用不到金鑰，沒同意就問")
        do {
            _ = try await makePolisher().title(text: "稿", vocabulary: [])
            XCTFail("應該要拋錯")
        } catch {
            XCTAssertEqual(error as? OpenAIClient.Failure, .missingAPIKey)
        }
    }

    func test沒同意才要問() {
        XCTAssertTrue(AIConsentRequest.isNeeded)
        settings.declineAIConsent()
        XCTAssertTrue(AIConsentRequest.isNeeded, "說過不要的人自己按了 AI 功能，再問一次")
        settings.grantAIConsent()
        XCTAssertFalse(AIConsentRequest.isNeeded)
    }

    func test同意後送得出去_等的時候收回_回來的字不用() async throws {
        settings.grantAIConsent()
        let polisher = makePolisher()
        let draft = try await polish("稿", with: polisher)
        XCTAssertEqual(draft, "稿。")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1)

        FakeOpenAIServer.onRequest = {
            UserDefaults.standard.set(
                AIConsent.declined.rawValue,
                forKey: AIConsent.defaultsKey
            )
        }
        await assertBlocked { _ = try await self.polish("稿", with: polisher) }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 2)
    }

    func test請求登記好才收回_送出前再查一次_伺服器一個都沒收到() async {
        settings.grantAIConsent()
        let client = makeClient {
            UserDefaults.standard.set(
                AIConsent.declined.rawValue,
                forKey: AIConsent.defaultsKey
            )
        }
        await assertBlocked {
            _ = try await client.send(
                path: Polisher.endpointPath,
                method: "POST",
                body: Data("稿".utf8),
                contentType: nil,
                timeoutSeconds: 5
            )
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0, "只靠回來再查，字已經送出去了")
    }

    func test收回同意_路上的文字請求真的被取消_問模型清單的不動() async {
        settings.grantAIConsent()
        FakeOpenAIServer.reply = .never
        let arrived = expectation(description: "兩個請求都到了")
        arrived.expectedFulfillmentCount = 2
        FakeOpenAIServer.onRequest = { arrived.fulfill() }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = ClaudeClient(session: session)

        let ended = expectation(description: "文字請求停下來")
        let text = Task {
            do {
                _ = try await client.send(
                    path: Polisher.endpointPath,
                    method: "POST",
                    body: Data("稿".utf8),
                    contentType: nil,
                    timeoutSeconds: 60
                )
            } catch {
                textFailure = error as? OpenAIClient.Failure
            }
            ended.fulfill()
        }
        let list = Task { try await client.listModels() }
        await fulfillment(of: [arrived], timeout: 10)

        // 假伺服器永遠不回，所以只有真的取消，文字那個才停得下來。
        settings.declineAIConsent()
        await client.cancelTextRequests()
        await fulfillment(of: [ended], timeout: 10)
        XCTAssertEqual(textFailure, .consentRequired)
        let left = await session.allTasks.filter { $0.state == .running }
        XCTAssertEqual(left.compactMap { $0.originalRequest?.url?.path }, ["/v1/models"])
        text.cancel()
        list.cancel()
    }
}

// MARK: - 工具

private extension AIConsentTests {
    func assertBlocked(
        _ work: () async throws -> Void,
        line: UInt = #line
    ) async {
        do {
            try await work()
            XCTFail("沒同意應該被擋下來", line: line)
        } catch {
            XCTAssertEqual(error as? OpenAIClient.Failure, .consentRequired, line: line)
        }
    }

    func polish(_ text: String, with polisher: Polisher) async throws -> String {
        try await polisher.polish(
            rawText: text,
            model: Polisher.tidyModel,
            style: .heavy,
            vocabulary: []
        )
    }

    func makeDefaults() throws -> UserDefaults {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    func makeClient(
        onRegistered: @escaping @Sendable () -> Void = {}
    ) -> ClaudeClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        return ClaudeClient(
            session: URLSession(configuration: configuration),
            onRegistered: onRegistered
        )
    }

    func makePolisher() -> Polisher {
        Polisher(client: makeClient(), retryBaseDelaySeconds: 0.01, route: { .ownKey })
    }
}
