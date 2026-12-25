@testable import MiSay
import XCTest

/// 走伺服器時每個功能送什麼：提示詞一個字都不帶、沒有值的不送、編號什麼時候沿用。只准在模擬器跑。
final class YuyinServerPayloadTests: XCTestCase {
    private let rewritePath = "/v1/rewrite"
    private let textReply = #"{"ok":true,"text":"好了","plan":"monthly","unit":"points","#
        + #""cost":1,"left":9}"#

    override func setUp() {
        YuyinFixture.setUp()
        for path in ["/v1/tidy", rewritePath, "/v1/passage"] {
            FakeYuyinServer.reply(path, .http(status: 200, body: textReply))
        }
        FakeYuyinServer.reply("/v1/title", .http(status: 200, body: #"{"ok":true,"title":"早起"}"#))
        FakeYuyinServer.reply(
            "/v1/review",
            .http(status: 200, body: #"{"ok":true,"titles":["甲","乙"],"unit":"points","cost":4}"#)
        )
        let topics = #"{"ok":true,"topics":[{"title":"一","summary":"講一","units":[1,2]}]}"#
        FakeYuyinServer.reply("/v1/split", .http(status: 200, body: topics))
    }

    override func tearDown() {
        YuyinFixture.tearDown()
    }

    func test六個功能都送得出去_欄位剛剛好_沒有提示詞和null() async throws {
        let polisher = try YuyinFixture.polisher()
        _ = try await polisher.title(text: "稿", vocabulary: [])
        _ = try await YuyinFixture.polish("稿", with: polisher)
        _ = try await YuyinFixture.rewrite("稿", with: polisher)
        let review = try await YuyinFixture.review("稿", with: polisher)
        XCTAssertEqual(review, .titles(["甲", "乙"]))
        let split = try await YuyinFixture.split("第一段\n\n第二段", with: polisher)
        XCTAssertEqual(split.topics.map(\.text), ["第一段\n\n第二段"])
        _ = try await YuyinFixture.shorten("稿", with: polisher)

        let shared: Set = ["ts", "account", "request_id"]
        let expected: [String: Set<String>] = [
            "/v1/title": ["text"],
            "/v1/tidy": ["text", "style", "batch_id"],
            rewritePath: ["text", "kind"],
            "/v1/review": ["text", "kind"],
            "/v1/split": ["units"],
            "/v1/passage": ["text", "kind"],
        ]
        for (path, own) in expected {
            let sent = FakeYuyinServer.received(path)
            XCTAssertEqual(sent.count, 1, path)
            let request = try XCTUnwrap(sent.first)
            XCTAssertEqual(Set(request.json.keys), own.union(shared), path)
            XCTAssertFalse(request.json.values.contains { $0 is NSNull }, path)
            let body = try XCTUnwrap(String(data: request.body, encoding: .utf8))
            for prompt in ["<transcript>", "你是", "不准", "claude-", "system"] {
                XCTAssertFalse(body.contains(prompt), "\(path) 帶了 \(prompt)")
            }
        }
        let units = FakeYuyinServer.received("/v1/split").first?.json["units"] as? [String]
        XCTAssertEqual(units, ["第一段", "第二段"], "不自己編號")
    }

    func test整理送的是存好的那份_重送一模一樣() async throws {
        let polisher = try YuyinFixture.polisher()
        let request = TidyRequest(text: "稿", style: .keepVoice, vocabulary: [" 芋音 ", ""])
        let saved = try JSONEncoder().encode(request)
        let reopened = try JSONDecoder().decode(TidyRequest.self, from: saved)
        XCTAssertEqual(reopened, request)
        _ = try await polisher.tidy(request)
        _ = try await polisher.tidy(reopened)

        let sent = FakeYuyinServer.received("/v1/tidy").map(\.json)
        XCTAssertEqual(sent.count, 2)
        for json in sent {
            XCTAssertEqual(json["request_id"] as? String, request.requestID.uuidString)
            XCTAssertEqual(json["batch_id"] as? String, request.batchID.uuidString)
            XCTAssertEqual(json["style"] as? String, "keepVoice")
            XCTAssertEqual(json["vocabulary"] as? [String], ["芋音"])
            XCTAssertTrue(json["ts"] is Int)
        }
        let renewed = request.renewed()
        XCTAssertNotEqual(renewed.requestID, request.requestID)
        XCTAssertEqual(renewed.batchID, request.batchID)
        XCTAssertEqual(renewed.vocabulary, request.vocabulary)
    }

    func test詞彙只送最後三百個() {
        let words = (1 ... 350).map { "詞\($0)" }
        let cleaned = ServerVocabulary.cleaned(words)
        XCTAssertEqual(cleaned?.count, ServerVocabulary.maxWords)
        XCTAssertEqual(cleaned?.first, "詞51")
        XCTAssertEqual(cleaned?.last, "詞350")
        XCTAssertNil(ServerVocabulary.cleaned([" ", ""]))
    }

    func test點數補充要求和交易有值才送() async throws {
        let purchase = FakePurchase(jws: "交易")
        let server = try YuyinFixture.server(purchase: purchase.purchase())
        _ = try await server.rewrite(
            text: "稿",
            kind: .threads,
            vocabulary: ["芋音"],
            instruction: " 短一點 ",
            points: 3
        )
        let json = try XCTUnwrap(FakeYuyinServer.received(rewritePath).first?.json)
        XCTAssertEqual(json["points"] as? Int, 3)
        XCTAssertEqual(json["instruction"] as? String, "短一點")
        XCTAssertEqual(json["jws"] as? String, "交易")
        XCTAssertEqual(json["kind"] as? String, "threads")
    }

    // MARK: - 自己按的功能的編號

    func test沒拿到結果再按一次_沿用編號_成功了才換() async throws {
        FakeYuyinServer.reply(
            rewritePath,
            .http(status: 502, body: YuyinFixture.refusal("bad_output")),
            .http(status: 200, body: "{}"),
            .http(status: 200, body: textReply)
        )
        let polisher = try YuyinFixture.polisher()
        for _ in 0 ..< 2 {
            let failed = try? await YuyinFixture.rewrite("稿", with: polisher)
            XCTAssertNil(failed)
        }
        // 重開過也一樣。
        let reopened = try YuyinFixture.polisher()
        _ = try await YuyinFixture.rewrite("稿", with: reopened)
        XCTAssertEqual(Set(rewriteIDs).count, 1, "回了但解不開，也還沒拿到")

        _ = try await YuyinFixture.rewrite("稿", with: reopened)
        XCTAssertEqual(rewriteIDs.count, 4)
        XCTAssertNotEqual(rewriteIDs[3], rewriteIDs[2])
        _ = try await YuyinFixture.rewrite("改過的稿", with: reopened)
        XCTAssertEqual(Set(rewriteIDs).count, 3)
    }

    func test編號不能再用的兩種_不自己重送_下次換新的() async throws {
        for code in ["already_done", "request_mismatch"] {
            FakeYuyinServer.reset()
            FakeYuyinServer.reply(
                rewritePath,
                .http(status: 409, body: YuyinFixture.refusal(code)),
                .http(status: 200, body: textReply)
            )
            let polisher = try YuyinFixture.polisher()
            let failed = try? await YuyinFixture.rewrite("稿", with: polisher)
            XCTAssertNil(failed)
            XCTAssertEqual(rewriteIDs.count, 1, code)
            _ = try await YuyinFixture.rewrite("稿", with: polisher)
            XCTAssertEqual(Set(rewriteIDs).count, 2, code)
        }
    }

    func test編號過一天就不沿用_存的東西裡沒有字() throws {
        let defaults = try YuyinFixture.defaults()
        let requests = OpenServerRequests(defaults: defaults)
        let content = TitleContent(text: "很私人的稿子", vocabulary: nil)
        let mark = try OpenServerRequests.fingerprint(path: rewritePath, content: content)
        let start = Date(timeIntervalSince1970: 1_798_084_800)
        let day = OpenServerRequests.lifetimeSeconds
        let first = requests.requestID(for: mark, now: start)
        XCTAssertEqual(requests.requestID(for: mark, now: start.addingTimeInterval(day - 1)), first)
        let stored = try XCTUnwrap(defaults.data(forKey: OpenServerRequests.defaultsKey))
        let text = try XCTUnwrap(String(data: stored, encoding: .utf8))
        XCTAssertFalse(text.contains("私人"))

        requests.remove(mark, requestID: UUID(), now: start)
        XCTAssertEqual(requests.requestID(for: mark, now: start), first, "別的編號不能刪到它")
        XCTAssertNotEqual(requests.requestID(for: mark, now: start.addingTimeInterval(day)), first)
    }

    private var rewriteIDs: [String] {
        FakeYuyinServer.received(rewritePath).compactMap { $0.json["request_id"] as? String }
    }
}
