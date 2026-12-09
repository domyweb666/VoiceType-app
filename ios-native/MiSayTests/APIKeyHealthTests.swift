@testable import MiSay
import XCTest

/// 片 U3b：設定那列「可以用／未設定／不能用／額度用完」怎麼判。用自己的 UserDefaults，不碰 App 真的紀錄。
final class APIKeyHealthTests: XCTestCase {
    private let suiteName = "APIKeyHealthTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    /// 每條測試從空的開始。
    private func makeHealth() throws -> APIKeyHealth {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return APIKeyHealth(defaults: defaults)
    }

    func test金鑰狀態沒金鑰就是未設定_不管紀錄寫什麼() throws {
        let health = try makeHealth()
        XCTAssertEqual(health.status(hasKey: false), .notSet)
        health.record(.invalidAPIKey(statusCode: 401))
        XCTAssertEqual(health.status(hasKey: false), .notSet)
        XCTAssertEqual(health.status(hasKey: false).title, "未設定")
    }

    func test金鑰狀態有金鑰但沒有任何紀錄當可以用() throws {
        let health = try makeHealth()
        XCTAssertEqual(health.status(hasKey: true), .usable)
        XCTAssertEqual(health.status(hasKey: true).title, "可以用")
        XCTAssertNil(health.lastSucceededAt)
    }

    func test金鑰狀態401是不能用_額度用完另外寫() throws {
        let health = try makeHealth()
        health.record(.invalidAPIKey(statusCode: 401))
        XCTAssertEqual(health.status(hasKey: true), .unusable)
        XCTAssertEqual(health.status(hasKey: true).title, "不能用")
        XCTAssertTrue(health.status(hasKey: true).needsAttention)

        health.record(.quotaExhausted)
        XCTAssertEqual(health.status(hasKey: true), .quotaExhausted)
        XCTAssertEqual(health.status(hasKey: true).title, "額度用完")
        XCTAssertTrue(health.status(hasKey: true).needsAttention)
    }

    func test金鑰狀態沒網路或OpenAI忙不改上一次的結果() throws {
        let health = try makeHealth()
        health.record(.quotaExhausted)
        health.record(.transport(.notConnectedToInternet))
        health.record(.rateLimited)
        health.record(.serverError(statusCode: 503))
        XCTAssertEqual(health.status(hasKey: true), .quotaExhausted)
    }

    func test金鑰狀態轉錄成功就可以用並記時間_驗證成功不記時間() throws {
        let health = try makeHealth()
        health.record(.invalidAPIKey(statusCode: 401))
        health.recordVerified()
        XCTAssertEqual(health.status(hasKey: true), .usable)
        XCTAssertNil(health.lastSucceededAt, "驗證沒整理東西，不寫上次整理成功")

        let succeededAt = Date(timeIntervalSince1970: 1_800_000_000)
        health.record(.quotaExhausted)
        health.recordTranscribed(at: succeededAt)
        XCTAssertEqual(health.status(hasKey: true), .usable)
        XCTAssertFalse(health.status(hasKey: true).needsAttention)
        XCTAssertEqual(health.lastSucceededAt, succeededAt)
    }

    func test金鑰狀態Apple本機轉成功不算金鑰的紀錄() throws {
        let health = try makeHealth()
        health.record(.quotaExhausted)
        health.recordTranscribed(by: .appleOnDevice, at: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(health.status(hasKey: true), .quotaExhausted)
        XCTAssertNil(health.lastSucceededAt)

        let succeededAt = Date(timeIntervalSince1970: 1_800_000_100)
        health.recordTranscribed(by: .openAI, at: succeededAt)
        XCTAssertEqual(health.status(hasKey: true), .usable)
        XCTAssertEqual(health.lastSucceededAt, succeededAt)
    }

    func test金鑰狀態失敗記下來並原樣交回() {
        XCTAssertEqual(APIKeyHealth.noted(.rateLimited), .rateLimited)
    }

    func test金鑰狀態換金鑰或刪金鑰清掉舊紀錄() throws {
        let health = try makeHealth()
        health.recordTranscribed(at: Date(timeIntervalSince1970: 1_800_000_000))
        health.record(.invalidAPIKey(statusCode: 401))
        health.reset()
        XCTAssertEqual(health.status(hasKey: true), .usable)
        XCTAssertNil(health.lastSucceededAt)
    }
}
