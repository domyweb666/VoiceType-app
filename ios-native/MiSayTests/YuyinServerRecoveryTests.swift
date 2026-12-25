import DeviceCheck
@testable import MiSay
import Security
import XCTest

/// 一時的狀況不能當成被拒絕：Apple 的驗證連不上、金鑰圈讀不到、還沒問到有沒有買。只准在模擬器跑。
final class YuyinServerRecoveryTests: XCTestCase {
    private let tidyPath = "/v1/tidy"
    private let done = FakeYuyinServer.Reply.http(status: 200, body: #"{"ok":true,"text":"好了"}"#)

    override func setUp() {
        YuyinFixture.setUp()
        FakeYuyinServer.reply(tidyPath, done)
    }

    override func tearDown() {
        YuyinFixture.tearDown()
    }

    // MARK: - App Attest

    func testApple一時連不上_不算驗證不過_下次用同一把() async throws {
        let device = FakeAttestDevice()
        let unavailable = Array(repeating: DCError.Code.serverUnavailable, count: 3)
        device.failAttestation(unavailable)
        XCTAssertEqual(unavailable.count, ServerRetry.maxAttempts)
        let failure = await failedSend(with: device)
        XCTAssertEqual(failure, .server(.deviceUnavailable))
        XCTAssertEqual(failure?.stopsAutomaticTidy, false)
        let identity = ServerIdentity(service: YuyinFixture.service)
        XCTAssertNil(try identity.attestKeyID(), "還沒註冊的不能拿去簽")
        XCTAssertEqual(try identity.unregisteredKeyID(), "key-1")

        let reopened = try YuyinFixture.server(device: device)
        _ = try await reopened.tidy(request())
        XCTAssertEqual(device.generatedCount, 1)
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).compactMap(\.keyID), ["key-1"])
        XCTAssertEqual(try identity.attestKeyID(), "key-1")
        XCTAssertNil(try identity.unregisteredKeyID())
    }

    func test還沒註冊的那把壞了_換一把() async throws {
        try ServerIdentity(service: YuyinFixture.service).saveUnregisteredKeyID("重裝前的")
        let device = FakeAttestDevice()
        device.failAttestation([.invalidKey])
        _ = try await YuyinFixture.server(device: device).tidy(request())
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).compactMap(\.keyID), ["key-1"])
    }

    func test金鑰圈一時讀不到是暫時的_Apple不認才是驗證不過() {
        let locked = ServerIdentity.Failure.keychain(errSecInteractionNotAllowed)
        XCTAssertEqual(YuyinServer.failure(from: locked), .server(.deviceUnavailable))
        let refused = YuyinServer.failure(from: DCError(.invalidKey))
        XCTAssertEqual(refused, .server(.deviceUnverified))
        XCTAssertTrue(refused.stopsAutomaticTidy)
    }

    // MARK: - 訂閱

    func test還沒問到有沒有買_說不行就重問一次再送() async throws {
        let refusals = [
            YuyinFixture.refusal("quota", extra: #","unit":"chars","left":0"#),
            YuyinFixture.refusal("needs_purchase"),
        ]
        for refusal in refusals {
            FakeYuyinServer.reset()
            FakeYuyinServer.reply(tidyPath, .http(status: 402, body: refusal), done)
            let purchase = FakePurchase(fresh: "剛問到的", hasAnswer: false)
            _ = try await YuyinFixture.server(purchase: purchase.purchase()).tidy(request())
            let sent = FakeYuyinServer.received(tidyPath).map { $0.json["jws"] as? String }
            XCTAssertEqual(sent, [nil, "剛問到的"])
            XCTAssertEqual(purchase.refreshCount, 1)
        }
    }

    func testApple說過沒買_不重問() async throws {
        let refusal = YuyinFixture.refusal("quota", extra: #","unit":"chars","left":0"#)
        FakeYuyinServer.reply(tidyPath, .http(status: 402, body: refusal))
        let purchase = FakePurchase(fresh: "不該問到")
        let server = try YuyinFixture.server(purchase: purchase.purchase())
        do {
            _ = try await server.tidy(request())
            XCTFail("應該是額度不夠")
        } catch {
            XCTAssertEqual(FakeYuyinServer.received(tidyPath).count, 1)
            XCTAssertEqual(purchase.refreshCount, 0)
        }
    }

    // MARK: - 工具

    private func request() -> TidyRequest {
        TidyRequest(text: "甲", style: .heavy, vocabulary: [])
    }

    private func failedSend(with device: FakeAttestDevice) async -> OpenAIClient.Failure? {
        do {
            _ = try await YuyinFixture.server(device: device).tidy(request())
            XCTFail("應該送不出去")
            return nil
        } catch {
            return error as? OpenAIClient.Failure
        }
    }
}
