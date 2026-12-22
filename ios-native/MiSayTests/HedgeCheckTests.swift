@testable import MiSay
import XCTest

/// 改寫後核對數字：少了原篇的「大概、左右、不到」才標。句子都是自編的。
final class HedgeCheckTests: XCTestCase {
    private let source = """
    我裡面有三千多則，真的有拿來用的，大概不到一百則。
    這個方法去年五月開始用，存的量大概剩以前的四分之一左右。我換過四套，問題都一樣。
    """

    func test標題少了大概_標在標題() {
        let findings = check(title: "我真的用到的不到一百則", body: "大概不到一百則。")

        XCTAssertEqual(findings.count, 1)
        XCTAssertEqual(findings.first?.isInTitle, true)
        XCTAssertEqual(findings.first?.missing, ["大概"])
        XCTAssertEqual(findings.first?.excerpt.word, "一百")
        XCTAssertEqual(findings.first?.original.word, "一百")
    }

    func test不到也少了_兩個都講() {
        XCTAssertEqual(check(body: "我只用到一百則。").first?.missing, ["大概", "不到"])
        XCTAssertEqual(check(body: "我只用到 100 則。").first?.missing, ["大概", "不到"])
    }

    func test四分之一讀成一個數字_位置對得上() {
        let body = "讓我存的量剩四分之一，寫東西變快。"
        let finding = check(body: body).first

        XCTAssertEqual(finding?.excerpt.word, "四分之一")
        XCTAssertEqual(finding?.range, 6 ..< 10)
        XCTAssertEqual(finding?.missing, ["大概"])
    }

    func test留了其中一個說法_不標() {
        XCTAssertTrue(check(body: "存的量剩以前的四分之一左右。").isEmpty)
        XCTAssertTrue(check(body: "存的量約四分之一。").isEmpty)
        XCTAssertTrue(check(body: "大概不到一百則。").isEmpty)
    }

    func test原篇沒帶的不標() {
        XCTAssertTrue(check(body: "三千則筆記，換過四套，五月開始用。").isEmpty)
        XCTAssertTrue(check(source: "花了大概 20 天，對，就是 20 天。", body: "花了 20 天。").isEmpty)
    }

    func test小的數字_後面的字不同就不是同一件事() {
        XCTAssertTrue(check(source: "我做了大概三年。", body: "今天講三件事。").isEmpty)
        XCTAssertEqual(check(source: "我做了大概三年。", body: "我做了三年。").count, 1)
    }

    func test找不到後面的數字_不算不到() {
        XCTAssertTrue(check(source: "我找不到 20 個人。", body: "我要找 20 個人。").isEmpty)
    }

    func test空的不當掉() {
        XCTAssertTrue(check(source: "", body: "").isEmpty)
        XCTAssertTrue(check(body: "").isEmpty)
    }

    @MainActor
    func test那張頁和底下那句的字() throws {
        let finding = try XCTUnwrap(check(title: "只有一百則").first)

        XCTAssertEqual(HedgeSheet.caption(finding), "標題・少了「大概」「不到」")
        XCTAssertEqual(
            TranscriptStatusStrip.lostHedgesMessage(2),
            "2 個數字少了「大概」這類字。"
        )
        XCTAssertEqual(kind(note: nil), .lostHedges(2))
        XCTAssertEqual(kind(note: "存好了"), .note("存好了"))
    }

    @MainActor
    private func kind(note: String?) -> TranscriptStatusStrip.Kind {
        TranscriptStatusStrip.kind(
            isPolishing: false,
            polishFailed: false,
            saveFailed: false,
            note: note,
            lostHedges: 2
        )
    }

    private func check(
        source: String? = nil,
        title: String? = nil,
        body: String = ""
    ) -> [HedgeCheck.Finding] {
        HedgeCheck(source: source ?? self.source, title: title, body: body).findings
    }
}
