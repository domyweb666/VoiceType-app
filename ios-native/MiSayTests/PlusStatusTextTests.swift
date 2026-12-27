@testable import MiSay
import XCTest

/// 訂閱狀態頁每種狀態寫什麼，和付費頁的比較表。
final class PlusStatusTextTests: XCTestCase {
    private let dates = PlusDates(timeZone: TimeZone(identifier: "Asia/Taipei") ?? .current)
    private let prices: [PlusPlan: String] = [.monthly: "NT$390", .yearly: "NT$2,990"]

    // MARK: - 哪天扣多少

    func test試用中_寫哪天扣多少和哪天以前取消() throws {
        let text = try makeText(isTrial: true, renews: true)
        XCTAssertEqual(
            text.notice,
            PlusStatusText.Notice(
                caption: "試用中",
                headline: "12 月 27 日扣 NT$2,990",
                detail: "不想續訂，12 月 25 日以前按「管理訂閱」取消，就不會扣款。"
            )
        )
        XCTAssertEqual(text.planText, "年繳 NT$2,990")
        XCTAssertNil(text.nextChargeText)
        XCTAssertNil(text.manageNote)
    }

    func test試用中換成月繳_金額和方案都跟著換() throws {
        let text = try makeText(isTrial: true, renews: true, next: .monthly)
        XCTAssertEqual(text.notice?.headline, "12 月 27 日扣 NT$390")
        XCTAssertEqual(text.planText, "月繳 NT$390")
    }

    func test試用中讀不到價格_寫方案不寫金額() throws {
        let text = try makeText(isTrial: true, renews: true, prices: [:])
        XCTAssertEqual(text.notice?.headline, "12 月 27 日扣年繳")
        XCTAssertEqual(text.planText, "年繳")
    }

    func test試用中已取消_沒有扣款日那行大字() throws {
        let text = try makeText(isTrial: true, renews: false)
        XCTAssertNil(text.notice?.headline)
        XCTAssertEqual(text.notice?.detail, "已取消，可用到 12 月 27 日，不會扣款。")
        XCTAssertNil(text.points.footnote)
    }

    func test已訂閱() throws {
        let text = try makeText(isTrial: false, renews: true)
        XCTAssertNil(text.notice)
        XCTAssertEqual(text.nextChargeText, "2026 年 12 月 27 日")
        XCTAssertEqual(
            text.manageNote,
            "要取消、要換成月繳，都按「管理訂閱」。"
                + "取消之後，芋音 Plus 和點數還能用到 2026 年 12 月 27 日。"
        )
    }

    func test已訂閱排好換方案_下次扣款寫新的金額() throws {
        let text = try makeText(isTrial: false, renews: true, next: .monthly)
        XCTAssertEqual(text.planText, "年繳 NT$2,990")
        XCTAssertEqual(text.nextChargeText, "2026 年 12 月 27 日，月繳 NT$390")
    }

    func test已取消續訂_不寫下次扣款() throws {
        let text = try makeText(isTrial: false, renews: false)
        XCTAssertEqual(text.notice?.detail, "已取消續訂，可以用到 2026 年 12 月 27 日。")
        XCTAssertNil(text.nextChargeText)
        XCTAssertNil(text.manageNote)
    }

    func test扣款失敗_寫用到哪天和改付款方式() throws {
        let grace = try day(2027, 1, 30)
        let text = try makeText(isTrial: false, renews: true, graceUntil: grace)
        XCTAssertEqual(text.notice?.detail, "Apple 這次沒扣到款，1 月 30 日以前還能用。")
        XCTAssertEqual(text.notice?.buttonTitle, "改付款方式")
        XCTAssertNil(text.nextChargeText)
    }

    // MARK: - 點數

    func test點數_有讀到() throws {
        let status = try decoded(ServerStatusTests.monthly)
        let text = try makeText(isTrial: false, renews: true, status: status)
        XCTAssertEqual(text.points.caption, "點數")
        XCTAssertEqual(text.points.headline, "還有 575 點")
        XCTAssertEqual(text.points.number, "575")
        XCTAssertEqual(try XCTUnwrap(text.points.fraction), 575.0 / 600.0, accuracy: 0.001)
        XCTAssertEqual(text.points.detail, "可以整理約 11.5 小時錄音，或改寫約 57 篇。")
        let footnote = try XCTUnwrap(text.points.footnote)
        XCTAssertTrue(footnote.hasSuffix("再給 600 點，沒用完的不留。"))
        XCTAssertEqual(
            text.points.spoken,
            "點數，還有 575 點，可以整理約 11.5 小時錄音，或改寫約 57 篇。，\(footnote)"
        )
    }

    func test點數_取消續訂的不寫到期後再給() throws {
        let status = try decoded(ServerStatusTests.monthly)
        let text = try makeText(isTrial: false, renews: false, status: status)
        XCTAssertNil(text.points.footnote)
    }

    func test點數_試用中寫付費後換成多少() throws {
        let status = try decoded(ServerStatusTests.monthly)
        let text = try makeText(isTrial: true, renews: true, status: status)
        XCTAssertEqual(text.points.caption, "試用的點數")
        XCTAssertEqual(text.points.footnote, "開始付費那天換成每月 600 點，試用剩的不帶過去。")
    }

    func test點數_沒讀到不放數字() throws {
        let points = try makeText(isTrial: false, renews: true).points
        XCTAssertEqual(points.headline, "連上網路後更新")
        XCTAssertNil(points.number)
        XCTAssertNil(points.detail)
        XCTAssertNil(points.footnote)
    }

    func test數字_千分位和一位小數_往下取() {
        XCTAssertEqual(PlusNumber.text(15000), "15,000")
        XCTAssertEqual(PlusNumber.text(9.0), "9")
        XCTAssertEqual(PlusNumber.text(2.5), "2.5")
        XCTAssertEqual(PlusNumber.text(2.58), "2.5")
    }

    // MARK: - 比較表

    func test比較表_數字從伺服器來_一格一格唸欄名() throws {
        let table = try PlusComparison(rules: decoded(ServerStatusTests.free).rules)
        XCTAssertEqual(table.plusNote, "每月 600 點")
        XCTAssertEqual(table.summary, "600 點，夠整理 8 小時，再改寫 20 篇。")
        let tidy = table.rows[1]
        XCTAssertEqual(
            tidy.spoken(tidy.free, column: PlusComparison.freeColumn),
            "AI 整理，免費版，每月約 40 分鐘，10,000 字"
        )
        XCTAssertEqual(
            tidy.spoken(tidy.plus, column: PlusComparison.plusColumn),
            "AI 整理，Plus，每小時 50 點，約 15,000 字"
        )
    }

    func test比較表_沒讀到伺服器就一個數字都沒有() {
        let table = PlusComparison(rules: nil)
        XCTAssertNil(table.plusNote)
        XCTAssertNil(table.summary)
        let cells = table.rows.flatMap { [$0.free, $0.plus] }
        let shown = cells.map(\.spokenText).joined() + cells.map(\.text).joined()
        XCTAssertNil(shown.rangeOfCharacter(from: .decimalDigits))
    }

    @MainActor
    func test點數怎麼算_數字從伺服器來() throws {
        XCTAssertEqual(
            try PaywallDetails.pointsNote(decoded(ServerStatusTests.free).rules),
            "照字數扣，按之前會先寫要扣幾點，沒做成的不扣。沒用完的不留到下一期。"
                + "訂閱結束，點數就不能用了。改寫一次最多 6,000 字。"
        )
    }

    @MainActor
    func test改寫種類是六種_名稱照程式() {
        XCTAssertEqual(RewriteKind.allCases.count, 6)
        XCTAssertEqual(
            PaywallDetails.kindsNote,
            "知識文章、SEO 文章、YouTube 口播稿、Threads 串文、電子報、重點與金句。"
                + "改好另外存一份，原本的稿子不動。"
        )
    }

    // MARK: - 材料

    private func makeText(
        isTrial: Bool,
        renews: Bool,
        next: PlusPlan? = nil,
        graceUntil: Date? = nil,
        status: ServerStatus? = nil,
        prices: [PlusPlan: String]? = nil
    ) throws -> PlusStatusText {
        var subscription = try PlusSubscription(
            transactionID: 1,
            originalID: 1,
            plan: .yearly,
            expiresAt: day(2026, 12, 27),
            isTrial: isTrial,
            jws: "假憑證"
        )
        subscription.renewal = PlusSubscription.Renewal(
            willAutoRenew: renews,
            nextPlan: next,
            graceUntil: graceUntil
        )
        return PlusStatusText(
            subscription: subscription,
            status: status,
            prices: prices ?? self.prices,
            dates: dates
        )
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        let parts = DateComponents(year: year, month: month, day: day, hour: 15)
        return try XCTUnwrap(dates.calendar.date(from: parts))
    }

    private func decoded(_ json: String) throws -> ServerStatus {
        try JSONDecoder().decode(ServerStatus.self, from: Data(json.utf8))
    }
}
