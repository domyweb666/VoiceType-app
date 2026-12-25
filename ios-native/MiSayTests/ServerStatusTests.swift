@testable import MiSay
import XCTest

/// `/v1/status` 解不解得開，點數公式跟伺服器的 `pointsFor` 一不一樣。
final class ServerStatusTests: XCTestCase {
    static let rules = #"""
    {"monthly_points":600,"trial_points":150,"trial_hours":3,
    "free_monthly_chars":10000,"free_min_chars":100,"free_monthly_minutes":40,
    "chars_per_hour":15000,"points_per_hour":50,"points_per_rewrite":10,
    "rewrite_example_chars":3000,"plus_example":{"hours":8,"rewrites":20},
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
    "free":{"left_chars":2400,"monthly_chars":10000,"resets_at":1798732800},
    "rules":\#(rules)}
    """#
    static let monthly = #"""
    {"ok":true,"plan":"monthly","is_trial":false,
    "points":{"left":575,"hours":11.5,"rewrites":57},
    "next_grant":{"at":1800676800,"points":600},
    "subscription":{"product_id":"org.domyweb.misay.plus.monthly",
    "expires_at":1800676800,"grace_until":null,"auto_renew":true},
    "free":{"left_chars":10000,"monthly_chars":10000,"resets_at":1798732800},
    "rules":\#(rules)}
    """#

    func test免費的() throws {
        let status = try decoded(Self.free)
        XCTAssertFalse(status.isPlus)
        XCTAssertNil(status.points)
        XCTAssertNil(status.nextGrant)
        XCTAssertNil(status.subscription)
        XCTAssertEqual(status.free.leftChars, 2400)
        XCTAssertEqual(status.rules.monthlyPoints, 600)
    }

    func test月繳的() throws {
        let status = try decoded(Self.monthly)
        XCTAssertTrue(status.isPlus)
        XCTAssertEqual(status.points?.left, 575)
        XCTAssertEqual(status.nextGrant?.points, 600)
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
