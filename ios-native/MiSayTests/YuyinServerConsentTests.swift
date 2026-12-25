@testable import MiSay
import XCTest

/// 芋音伺服器那條的同意：沒同意，帶文字的一個都不准出去；收回時路上的要取消。跟 `AIConsentTests` 同一套。
@MainActor
final class YuyinServerConsentTests: XCTestCase {
    private let settings = AppSettings.shared
    private let statusPath = "/v1/status"
    private let tidyPath = "/v1/tidy"

    override func setUp() async throws {
        YuyinFixture.setUp()
    }

    override func tearDown() async throws {
        YuyinFixture.tearDown()
    }

    func test沒同意_六個功能都不送_連註冊都不去() async throws {
        settings.resetAIConsent()
        for isDeclined in [false, true] {
            if isDeclined {
                settings.declineAIConsent()
            }
            let polisher = try YuyinFixture.polisher()
            await assertBlocked { _ = try await polisher.title(text: "稿", vocabulary: []) }
            await assertBlocked { _ = try await YuyinFixture.polish("稿", with: polisher) }
            await assertBlocked { _ = try await YuyinFixture.rewrite("稿", with: polisher) }
            await assertBlocked { _ = try await YuyinFixture.review("稿", with: polisher) }
            await assertBlocked { _ = try await YuyinFixture.split("稿", with: polisher) }
            await assertBlocked { _ = try await YuyinFixture.shorten("稿", with: polisher) }
        }
        XCTAssertEqual(FakeYuyinServer.receivedCount, 0)
    }

    func test沒同意也能查點數() async throws {
        settings.resetAIConsent()
        FakeYuyinServer.reply(statusPath, .http(status: 200, body: ServerStatusTests.free))
        let status = try await YuyinFixture.server().status()
        XCTAssertEqual(status.plan, .free)
        let sent = try XCTUnwrap(FakeYuyinServer.received(statusPath).first)
        XCTAssertEqual(Set(sent.json.keys), ["ts", "account"])
    }

    func test登記好才收回_送出前再看一次_伺服器沒收到字() async throws {
        let server = try YuyinFixture.server {
            // 註冊也會走到這裡，所以等註冊完才收回。
            if !FakeYuyinServer.received("/v1/attest/register").isEmpty {
                UserDefaults.standard.set(
                    AIConsent.declined.rawValue,
                    forKey: AIConsent.defaultsKey
                )
            }
        }
        await assertBlocked { _ = try await server.tidy(Self.request) }
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).count, 0)
    }

    func test收回同意_路上的文字請求被取消_查點數的不動() async throws {
        FakeYuyinServer.reply(tidyPath, .never)
        FakeYuyinServer.reply(statusPath, .never)
        let textArrived = expectation(description: "文字請求到了")
        let statusArrived = expectation(description: "查點數到了")
        FakeYuyinServer.onRequest { path in
            if path == "/v1/tidy" {
                textArrived.fulfill()
            } else if path == "/v1/status" {
                statusArrived.fulfill()
            }
        }
        let session = FakeYuyinServer.session()
        defer { session.invalidateAndCancel() }
        let server = try YuyinFixture.server(session: session)
        let text = Task { try await server.tidy(Self.request) }
        await fulfillment(of: [textArrived], timeout: 10)
        // 假伺服器不會回報正文送到哪，同一條隊伍的第二個排不進來，所以查點數用另一條。
        let other = try YuyinFixture.server(session: session)
        let status = Task { try await other.status() }
        await fulfillment(of: [statusArrived], timeout: 10)

        settings.declineAIConsent()
        await server.cancelTextRequests()
        let result = await text.result
        XCTAssertThrowsError(try result.get()) { error in
            XCTAssertEqual(error as? OpenAIClient.Failure, .consentRequired)
        }
        let left = await session.allTasks.filter { $0.state == .running }
        XCTAssertEqual(left.compactMap { $0.originalRequest?.url?.path }, [statusPath])
        status.cancel()
    }

    func test等的時候收回_回來的字不收() async throws {
        FakeYuyinServer.reply(tidyPath, .http(status: 200, body: #"{"ok":true,"text":"稿"}"#))
        FakeYuyinServer.onRequest { path in
            if path == "/v1/tidy" {
                UserDefaults.standard.set(
                    AIConsent.declined.rawValue,
                    forKey: AIConsent.defaultsKey
                )
            }
        }
        let server = try YuyinFixture.server()
        await assertBlocked { _ = try await server.tidy(Self.request) }
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).count, 1)
    }

    private static let request = TidyRequest(text: "稿", style: .heavy, vocabulary: [])

    private func assertBlocked(_ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("沒同意不准送")
        } catch {
            XCTAssertEqual(error as? OpenAIClient.Failure, .consentRequired)
        }
    }
}
