@testable import MiSay
import os
import XCTest

/// 芋音伺服器的連線層：註冊、簽名、補時間、重送、交易。只准在模擬器跑。
final class YuyinServerTests: XCTestCase {
    private let tidyPath = "/v1/tidy"
    private let registerPath = "/v1/attest/register"
    private let tidied = #"{"ok":true,"text":" 稿。\n","plan":"free","unit":"chars","#
        + #""cost":100,"left":2400}"#

    override func setUp() {
        YuyinFixture.setUp()
        FakeYuyinServer.reply(tidyPath, .http(status: 200, body: tidied))
    }

    override func tearDown() {
        YuyinFixture.tearDown()
    }

    // MARK: - 註冊與簽名

    func test同時來好幾個_只註冊一把_都用同一把同一個帳號() async throws {
        let device = FakeAttestDevice()
        let server = try YuyinFixture.server(device: device)
        let count = 5
        try await withThrowingTaskGroup(of: Void.self) { group in
            for number in 0 ..< count {
                group.addTask { _ = try await server.tidy(Self.request("第 \(number) 塊")) }
            }
            try await group.waitForAll()
        }
        XCTAssertEqual(device.generatedCount, 1)
        XCTAssertEqual(FakeYuyinServer.received(registerPath).count, 1)
        let sent = FakeYuyinServer.received(tidyPath)
        XCTAssertEqual(sent.count, count)
        XCTAssertEqual(Set(sent.compactMap(\.keyID)), ["key-1"])
        XCTAssertEqual(Set(sent.compactMap { $0.json["account"] as? String }).count, 1)
    }

    func test重開之後不用再註冊_帳號也還在() async throws {
        let first = try YuyinFixture.server()
        _ = try await first.tidy(Self.request("甲"))
        let device = FakeAttestDevice()
        let reopened = try YuyinFixture.server(device: device)
        _ = try await reopened.tidy(Self.request("乙"))
        XCTAssertEqual(device.generatedCount, 0)
        let accounts = FakeYuyinServer.received(tidyPath)
            .compactMap { $0.json["account"] as? String }
        XCTAssertEqual(accounts.count, 2)
        XCTAssertEqual(Set(accounts).count, 1)
    }

    func test重裝過_金鑰簽不了_換一把再送() async throws {
        let device = FakeAttestDevice()
        let server = try YuyinFixture.server(device: device)
        _ = try await server.tidy(Self.request("甲"))
        device.lose("key-1")
        _ = try await server.tidy(Self.request("乙"))
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).compactMap(\.keyID), ["key-1", "key-2"])
    }

    func test伺服器說沒註冊過_換一把_編號照舊() async throws {
        FakeYuyinServer.reply(
            tidyPath,
            .http(status: 401, body: YuyinFixture.refusal("not_registered")),
            .http(status: 200, body: tidied)
        )
        let server = try YuyinFixture.server()
        _ = try await server.tidy(Self.request("甲"))
        let sent = FakeYuyinServer.received(tidyPath)
        XCTAssertEqual(sent.compactMap(\.keyID), ["key-1", "key-2"])
        XCTAssertEqual(Set(sent.compactMap { $0.json["request_id"] as? String }).count, 1)
    }

    func test註冊失敗的那把不存_下次重新來() async throws {
        FakeYuyinServer.reply(
            registerPath,
            .http(status: 503, body: YuyinFixture.refusal("not_ready")),
            .http(status: 200, body: #"{"ok":true}"#)
        )
        let server = try YuyinFixture.server()
        let failure = await thrown { _ = try await server.tidy(Self.request("甲")) }
        XCTAssertEqual(refusal(failure)?.error, "not_ready")
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).count, 0)
        _ = try await server.tidy(Self.request("甲"))
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).compactMap(\.keyID), ["key-2"])
    }

    func test沒有AppAttest_一個都不送() async throws {
        let server = try YuyinFixture.server(device: FakeAttestDevice(isSupported: false))
        let failure = await thrown { _ = try await server.status() }
        XCTAssertEqual(failure, .server(.deviceUnverified))
        XCTAssertEqual(FakeYuyinServer.receivedCount, 0)
    }

    // MARK: - 重送

    func test時間不準_補正再送_之後的都照補() async throws {
        let serverSeconds = 1_000_000_000
        FakeYuyinServer.reply(
            tidyPath,
            .http(status: 400, body: YuyinFixture.refusal("clock", extra: #","now":1000000000"#)),
            .http(status: 200, body: tidied)
        )
        let server = try YuyinFixture.server()
        _ = try await server.tidy(Self.request("甲"))
        _ = try await server.tidy(Self.request("乙"))
        let times = FakeYuyinServer.received(tidyPath).compactMap { $0.json["ts"] as? Int }
        XCTAssertEqual(times.count, 3)
        XCTAssertGreaterThan(times[0], serverSeconds + 60)
        XCTAssertEqual(Double(times[1]), Double(serverSeconds), accuracy: 30)
        XCTAssertEqual(Double(times[2]), Double(serverSeconds), accuracy: 30)
    }

    func test時間補正的算法() {
        let clock = ServerClock()
        let phone = Date(timeIntervalSince1970: 1000)
        XCTAssertEqual(clock.seconds(now: phone), 1000)
        clock.correct(serverSeconds: 1600, now: phone)
        XCTAssertEqual(clock.seconds(now: phone.addingTimeInterval(10)), 1610)
    }

    func test斷線最多送三次_編號不變() async throws {
        FakeYuyinServer.reply(tidyPath, .failure(.networkConnectionLost))
        let server = try YuyinFixture.server()
        let failure = await thrown { _ = try await server.tidy(Self.request("甲")) }
        XCTAssertEqual(failure, .transport(.networkConnectionLost))
        let sent = FakeYuyinServer.received(tidyPath)
        XCTAssertEqual(sent.count, ServerRetry.maxAttempts)
        XCTAssertEqual(Set(sent.compactMap { $0.json["request_id"] as? String }).count, 1)
    }

    func test做到一半被截掉的不自己重送() async throws {
        FakeYuyinServer.reply(
            tidyPath,
            .http(status: 502, body: YuyinFixture.refusal("cut_off"))
        )
        let server = try YuyinFixture.server()
        let failure = await thrown { _ = try await server.tidy(Self.request("甲")) }
        XCTAssertEqual(refusal(failure)?.message, "伺服器的話")
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).count, 1)
    }

    func test取消了就停_隊伍不會卡住() async throws {
        FakeYuyinServer.reply(tidyPath, .never)
        let arrived = expectation(description: "到了")
        FakeYuyinServer.onRequest { path in
            if path == "/v1/tidy" {
                arrived.fulfill()
            }
        }
        let server = try YuyinFixture.server()
        let task = Task { try await server.tidy(Self.request("甲")) }
        await fulfillment(of: [arrived], timeout: 10)
        task.cancel()
        let result = await task.result
        XCTAssertThrowsError(try result.get()) { error in
            XCTAssertEqual(error as? OpenAIClient.Failure, .transport(.cancelled))
        }

        FakeYuyinServer.onRequest { _ in }
        FakeYuyinServer.reply(tidyPath, .http(status: 200, body: tidied))
        let reply = try await server.tidy(Self.request("乙"))
        XCTAssertEqual(reply.text, "稿。")
    }

    // MARK: - 訂閱

    func test說沒買_重拿到新的交易才再送() async throws {
        FakeYuyinServer.reply(
            tidyPath,
            .http(status: 402, body: YuyinFixture.refusal("needs_purchase")),
            .http(status: 200, body: tidied)
        )
        let purchase = FakePurchase(jws: "舊的", fresh: "新的")
        let server = try YuyinFixture.server(purchase: purchase.purchase())
        _ = try await server.tidy(Self.request("甲"))
        let sent = FakeYuyinServer.received(tidyPath).compactMap { $0.json["jws"] as? String }
        XCTAssertEqual(sent, ["舊的", "新的"])
        XCTAssertEqual(purchase.refreshCount, 1)
    }

    func test說沒買_重拿還是同一筆就不送了() async throws {
        FakeYuyinServer.reply(
            tidyPath,
            .http(status: 402, body: YuyinFixture.refusal("needs_purchase"))
        )
        let purchase = FakePurchase(jws: "同一筆", fresh: "同一筆")
        let server = try YuyinFixture.server(purchase: purchase.purchase())
        let failure = await thrown { _ = try await server.tidy(Self.request("甲")) }
        XCTAssertEqual(refusal(failure)?.isOutOfAllowance, true)
        XCTAssertEqual(FakeYuyinServer.received(tidyPath).count, 1)
    }

    func test扣了才重讀剩多少_取標題和查點數不用() async throws {
        let spentCount = OSAllocatedUnfairLock(initialState: 0)
        let reread = expectation(description: "重讀")
        let purchase = FakePurchase().purchase {
            spentCount.withLock { $0 += 1 }
            reread.fulfill()
        }
        FakeYuyinServer.reply("/v1/title", .http(status: 200, body: #"{"ok":true,"title":"早起"}"#))
        let server = try YuyinFixture.server(purchase: purchase)
        let title = try await server.title(text: "稿", vocabulary: [])
        XCTAssertEqual(title, "早起")
        XCTAssertEqual(spentCount.withLock { $0 }, 0)

        let reply = try await server.tidy(Self.request("甲"))
        XCTAssertEqual(
            reply,
            TidyReply(
                text: "稿。",
                charge: ServerCharge(plan: "free", unit: "chars", cost: 100, left: 2400)
            )
        )
        await fulfillment(of: [reread], timeout: 10)
        XCTAssertEqual(spentCount.withLock { $0 }, 1)
    }
}

// MARK: - 材料

private extension YuyinServerTests {
    static func request(_ text: String) -> TidyRequest {
        TidyRequest(text: text, style: .heavy, vocabulary: [])
    }

    func thrown(_ work: () async throws -> Void) async -> OpenAIClient.Failure? {
        do {
            try await work()
            XCTFail("應該要拋錯")
            return nil
        } catch {
            return error as? OpenAIClient.Failure
        }
    }

    func refusal(_ failure: OpenAIClient.Failure?) -> ServerRefusal? {
        guard case let .server(refusal) = failure else {
            return nil
        }
        return refusal
    }
}
