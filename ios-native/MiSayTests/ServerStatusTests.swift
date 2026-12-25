@testable import MiSay
import XCTest

/// `/v1/status` 解不解得開，點數公式跟伺服器的 `pointsFor` 一不一樣。
final class ServerStatusTests: XCTestCase {
    static let rules = #"""
    {"monthly_points":800,"max_points":1600,"trial_points":180,"trial_hours":3,
    "free_weekly_chars":2500,"free_min_chars":100,"free_weekly_minutes":10,
    "chars_per_hour":15000,"points_per_hour":50,"points_per_rewrite":10,
    "rewrite_example_chars":3000,"plus_example":{"hours":10,"rewrites":30},
    "min_points":1,"max_rewrite_chars":6000,"以後新加的":1,"prices":{
    "tidy":{"base":0,"chars_per_point":300,"min":1},
    "rewrite":{"base":0,"chars_per_point":300,"min":1},
    "review":{"base":3,"chars_per_point":2000,"min":1},
    "split":{"base":2,"chars_per_point":1500,"min":1},
    "passage":{"base":0,"chars_per_point":200,"min":2}}}
    """#
    static let free = #"""
    {"ok":true,"plan":"free","reason":"missing","is_trial":false,
    "points":null,"next_grant":null,"subscription":null,
    "free":{"left_chars":2400,"weekly_chars":2500,"resets_at":1798387200},
    "rules":\#(rules)}
    """#
    static let monthly = #"""
    {"ok":true,"plan":"monthly","is_trial":false,
    "points":{"left":790,"hours":15.5,"rewrites":79},
    "next_grant":{"at":1800676800,"points":800},
    "subscription":{"product_id":"org.domyweb.misay.plus.monthly",
    "expires_at":1800676800,"grace_until":null,"auto_renew":true},
    "free":{"left_chars":2500,"weekly_chars":2500,"resets_at":1798387200},
    "rules":\#(rules)}
    """#

    func test免費的() throws {
        let status = try decoded(Self.free)
        XCTAssertFalse(status.isPlus)
        XCTAssertNil(status.points)
        XCTAssertNil(status.nextGrant)
        XCTAssertNil(status.subscription)
        XCTAssertEqual(status.free.leftChars, 2400)
        XCTAssertEqual(status.rules.monthlyPoints, 800)
    }

    func test月繳的() throws {
        let status = try decoded(Self.monthly)
        XCTAssertTrue(status.isPlus)
        XCTAssertEqual(status.points?.left, 790)
        XCTAssertEqual(status.nextGrant?.points, 800)
        XCTAssertEqual(status.subscription?.productID, "org.domyweb.misay.plus.monthly")
        XCTAssertNil(status.subscription?.graceUntil)
    }

    func test認不得的方案當解不開_不猜成付費() {
        let unknown = Self.free.replacingOccurrences(of: #""plan":"free""#, with: #""plan":"神祕""#)
        XCTAssertThrowsError(try decoded(unknown))
    }

    func test點數公式_不足一點算一點_有底有最少() throws {
        let rules = try decoded(Self.free).rules
        // 每個功能：幾個字要幾點。
        let cases: [PlusRules.Feature: [Int: Int]] = [
            .tidy: [1: 1, 300: 1, 301: 2, 15000: 50],
            .rewrite: [3000: 10],
            .review: [1: 4, 2001: 5],
            .split: [1500: 3, 1501: 4],
            .passage: [10: 2, 401: 3],
        ]
        for (feature, expected) in cases {
            for (count, points) in expected {
                let text = String(repeating: "字", count: count)
                let label = "\(feature) \(count)"
                XCTAssertEqual(rules.points(for: feature, text: text), points, label)
            }
        }
        XCTAssertEqual(rules.points(for: .tidy, text: " 字 \n\n "), 1, "空白換行不算")
    }

    private func decoded(_ json: String) throws -> ServerStatus {
        try JSONDecoder().decode(ServerStatus.self, from: Data(json.utf8))
    }
}
