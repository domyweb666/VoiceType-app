@testable import MiSay
import XCTest

/// 伺服器說不行之後要不要再送：對著 app-servers「手機要接的」那張表，一列一個。
final class ServerRetryTests: XCTestCase {
    private let pace = ServerPace(retryBaseSeconds: 2, busySeconds: 5)

    func test斷線和AI忙共用三次_間隔加倍() {
        var retry = ServerRetry(pace: pace)
        XCTAssertEqual(retry.afterLost(), .wait(seconds: 2))
        XCTAssertEqual(retry.after(refused("ai_down"), sentPurchase: false), .wait(seconds: 4))
        XCTAssertEqual(retry.after(refused("ai_busy"), sentPurchase: false), .stop)
        XCTAssertEqual(retry.after(refused("unavailable"), sentPurchase: false), .stop)
        XCTAssertEqual(retry.afterLost(), .stop)
    }

    func test每一種暫時的錯第一次都會再送() {
        for code in ["ai_down", "ai_busy", "unavailable"] {
            var retry = ServerRetry(pace: pace)
            let step = retry.after(refused(code), sentPurchase: false)
            XCTAssertEqual(step, .wait(seconds: 2), code)
        }
    }

    func test上一次還在做_每五秒問一次_等滿五分鐘() {
        var retry = ServerRetry(pace: pace)
        for _ in 0 ..< ServerRetry.maxBusyWaits {
            XCTAssertEqual(retry.after(refused("busy"), sentPurchase: false), .wait(seconds: 5))
        }
        XCTAssertEqual(retry.after(refused("busy"), sentPurchase: false), .stop)
        XCTAssertEqual(retry.afterLost(), .wait(seconds: 2), "等上一次不算斷線的次數")
    }

    func test時間不準補一次_沒給時間就不補() {
        var retry = ServerRetry(pace: pace)
        let clock = refused("clock", extra: #","now":1798084800"#)
        let expected = ServerRetry.Step.fixClock(serverSeconds: 1_798_084_800)
        XCTAssertEqual(retry.after(clock, sentPurchase: false), expected)
        XCTAssertEqual(retry.after(clock, sentPurchase: false), .stop)

        var other = ServerRetry(pace: pace)
        XCTAssertEqual(other.after(refused("clock"), sentPurchase: false), .stop)
    }

    func test沒註冊過換一次金鑰() {
        var retry = ServerRetry(pace: pace)
        XCTAssertEqual(retry.after(refused("not_registered"), sentPurchase: false), .newKey)
        XCTAssertEqual(retry.after(refused("not_registered"), sentPurchase: false), .stop)
    }

    func test驗證不過先重簽再換金鑰_再不行就停() {
        var retry = ServerRetry(pace: pace)
        XCTAssertEqual(retry.after(refused("attest_failed"), sentPurchase: false), .resend)
        XCTAssertEqual(retry.after(refused("attest_failed"), sentPurchase: false), .newKey)
        XCTAssertEqual(retry.after(refused("attest_failed"), sentPurchase: false), .stop)
    }

    func test說沒買_有帶交易才重拿_只拿一次() {
        var retry = ServerRetry(pace: pace)
        XCTAssertEqual(retry.after(refused("needs_purchase"), sentPurchase: false), .stop)
        XCTAssertEqual(retry.after(refused("needs_purchase"), sentPurchase: true), .checkPurchase)
        XCTAssertEqual(retry.after(refused("needs_purchase"), sentPurchase: true), .stop)
    }

    func test額度用完_帶了交易卻算免費的字數才重拿() {
        let chars = refused("quota", extra: #","unit":"chars""#)
        let points = refused("quota", extra: #","unit":"points""#)
        var retry = ServerRetry(pace: pace)
        XCTAssertEqual(retry.after(points, sentPurchase: true), .stop)
        XCTAssertEqual(retry.after(chars, sentPurchase: false), .stop)
        XCTAssertEqual(retry.after(chars, sentPurchase: true), .checkPurchase)
        XCTAssertEqual(retry.after(chars, sentPurchase: true), .stop)
    }

    func test其他的和認不得的都不再送() {
        let codes = [
            "bad_request", "not_found", "bad_method", "already_done", "request_mismatch",
            "price_changed", "too_long", "refused", "too_fast", "too_many", "rate_limited",
            "cut_off", "bad_output", "budget", "not_ready", "以後新加的",
        ]
        for code in codes {
            var retry = ServerRetry(pace: pace)
            XCTAssertEqual(retry.after(refused(code), sentPurchase: true), .stop, code)
        }
        var retry = ServerRetry(pace: pace)
        let page = RefusedReply(statusCode: 502, data: Data("<html>".utf8))
        XCTAssertNil(page.code)
        XCTAssertEqual(page.failure, .serverError(statusCode: 502))
        XCTAssertEqual(retry.after(page, sentPurchase: true), .stop)
    }

    func test錯誤的每一格都解得出來_不可以自動重試() {
        let extra = #","unit":"points","need":12,"left":3,"next_at":1798084800,"plan":"monthly""#
        let quota = RefusedReply(
            statusCode: 402,
            data: Data(YuyinFixture.refusal("quota", extra: extra).utf8)
        )
        let expected = ServerRefusal(
            statusCode: 402,
            error: "quota",
            message: "伺服器的話",
            need: 12,
            left: 3,
            unit: "points",
            nextAt: Date(timeIntervalSince1970: 1_798_084_800)
        )
        XCTAssertEqual(quota.failure, .server(expected))
        XCTAssertFalse(quota.failure.isRetryable)
        XCTAssertFalse(expected.needsNewRequestID)

        let changed = refused("price_changed", extra: #","cost":7"#)
        guard case let .server(refusal) = changed.failure else {
            return XCTFail("要是伺服器說的")
        }
        XCTAssertEqual(refusal.cost, 7)
    }

    func test伺服器的失敗不寫進金鑰狀態() throws {
        let suiteName = "ServerRetryTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let health = APIKeyHealth(defaults: defaults)
        health.record(refused("attest_failed").failure)
        health.record(refused("quota").failure)
        XCTAssertEqual(health.status(hasKey: true), .usable)
    }

    private func refused(_ code: String, extra: String = "") -> RefusedReply {
        RefusedReply(statusCode: 400, data: Data(YuyinFixture.refusal(code, extra: extra).utf8))
    }
}
