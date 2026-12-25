@testable import MiSay
import XCTest

/// 文字稿頁按之前寫的字：扣幾點、還有幾點、標不標 Plus，讀屏怎麼唸。
final class PlusQuoteTests: XCTestCase {
    /// 1,200 字，中間的空白、換行不算。
    private let draft = String(repeating: "今天早上散步，\n ", count: 171) + "想到。"

    func test自己的金鑰什麼都不變() throws {
        let quote = try makeQuote(ServerStatusTests.monthly, route: .ownKey)
        XCTAssertEqual(quote.access, .ownKey)
        XCTAssertFalse(quote.isServer)
        assertSaysNothing(quote)
    }

    func test沒讀到狀態不寫數字也不擋() {
        for hasSubscription in [true, false] {
            let quote = PlusQuote(route: .server, status: nil, hasSubscription: hasSubscription)
            XCTAssertEqual(quote.access, .unknown)
            XCTAssertTrue(quote.isServer)
            assertSaysNothing(quote)
        }
    }

    func test剛買完伺服器還說免費不當成免費() throws {
        let quote = try makeQuote(ServerStatusTests.free, hasSubscription: true)
        XCTAssertEqual(quote.access, .unknown)
        assertSaysNothing(quote)
    }

    func test免費版標Plus() throws {
        let quote = try makeQuote(ServerStatusTests.free)
        XCTAssertTrue(quote.needsPlan)
        XCTAssertNil(quote.points(for: .rewrite, text: draft))
        XCTAssertEqual(quote.badge(nil), "Plus")
        XCTAssertEqual(quote.badge(nil, isEach: true), "Plus")
        XCTAssertEqual(
            quote.notice(costs: [nil]),
            PlusQuote.Notice(message: "標 Plus 的要訂閱才能用。", offersPlans: true)
        )
        XCTAssertEqual(quote.monthlyNote, "這個月還能整理 2,400 字")
        XCTAssertEqual(quote.spoken("知識文章", points: nil), "知識文章，Plus")
        XCTAssertTrue(quote.canAfford(nil))
    }

    func test伺服器說要訂閱狀態沒讀到也給得到方案() {
        let quote = PlusQuote(
            route: .server,
            status: nil,
            hasSubscription: false,
            isRefused: true
        )
        XCTAssertTrue(quote.needsPlan)
        XCTAssertNil(quote.monthlyNote)
    }

    func test訂了的寫這篇要扣幾點() throws {
        let quote = try makeQuote(ServerStatusTests.monthly)
        XCTAssertEqual(DictationStats.countCharacters(draft), 1200)
        XCTAssertEqual(quote.points(for: .rewrite, text: draft), 4)
        XCTAssertEqual(quote.points(for: .review, text: draft), 4)
        XCTAssertEqual(quote.points(for: .split, text: draft), 3)
        XCTAssertEqual(quote.points(for: .tidy, text: draft), 4)
        XCTAssertNil(quote.points(for: .rewrite, text: " \n"))
        XCTAssertEqual(quote.badge(4), "4 點")
        XCTAssertEqual(quote.badge(4, isEach: true), "每項 4 點")
        XCTAssertEqual(
            quote.notice(costs: [4, 3, nil]),
            PlusQuote.Notice(message: "還有 575 點。右邊是這篇要扣的點數。")
        )
        XCTAssertNil(quote.monthlyNote)
        XCTAssertEqual(quote.spoken("知識文章", points: 4), "知識文章，扣 4 點")
        XCTAssertEqual(
            quote.spoken("請 AI 看整篇", points: 4, isEach: true),
            "請 AI 看整篇，每項扣 4 點"
        )
        XCTAssertEqual(quote.passageNote(2), "這段扣 2 點")
    }

    /// 做好 400 字扣過 2 點，整篇 1,200 字是 4 點，接著做只扣 2 點。
    func test再整理一次接著做只補差額() throws {
        let quote = try makeQuote(ServerStatusTests.monthly)
        let done = String(repeating: "字", count: 400)
        let rest = String(repeating: "稿", count: 800)
        var round = TidyRound(style: .heavy)
        round.sources = [done]
        round.drafts = [done]
        round.chargedCharacters = 400
        XCTAssertEqual(quote.tidyPoints(for: done + rest, resuming: round), 2)
        XCTAssertEqual(quote.tidyPoints(for: done + rest, resuming: nil), 4)
    }

    /// 拆篇送的是切好的單位，不含換行；跟整份一起數要一樣。
    func test拆篇送出去的字數跟畫面算的一樣() {
        let sent = TopicUnits.cut(draft.trimmingCharacters(in: .whitespacesAndNewlines))
            .map(\.text)
            .joined()
        XCTAssertEqual(
            DictationStats.countCharacters(sent),
            DictationStats.countCharacters(draft)
        )
    }

    func test點數不夠的變灰() throws {
        let short = ServerStatusTests.monthly.replacingOccurrences(of: "575", with: "3")
        let quote = try makeQuote(short)
        XCTAssertFalse(quote.canAfford(4))
        XCTAssertTrue(quote.canAfford(3))
        XCTAssertTrue(quote.canAfford(nil))
        XCTAssertEqual(quote.notice(costs: [4, 3])?.message, "點數不夠，1 月 23 日再給 600 點。")
        XCTAssertEqual(quote.notice(costs: [3])?.message, "還有 3 點。右邊是這篇要扣的點數。")
        XCTAssertEqual(quote.passageNote(4), "點數不夠，1 月 23 日再給 600 點。")
    }

    func test點數用完() throws {
        let empty = ServerStatusTests.monthly.replacingOccurrences(of: "575", with: "0")
        let quote = try makeQuote(empty)
        XCTAssertFalse(quote.canAfford(nil))
        XCTAssertEqual(quote.notice(costs: [4])?.message, "點數用完了，1 月 23 日再給 600 點。")
    }

    func test伺服器算的點數不同就照伺服器的() throws {
        let status = try decoded(ServerStatusTests.monthly)
        let quote = PlusQuote(
            route: .server,
            status: status,
            hasSubscription: true,
            costs: [PlusCostKey(feature: .rewrite, characters: 1200): 5]
        )
        XCTAssertEqual(quote.points(for: .rewrite, text: draft), 5)
        XCTAssertEqual(quote.points(for: .tidy, text: draft), 4)
    }

    func test待轉錄的提示照路線與引擎() {
        XCTAssertEqual(OwnKeyNote.condition(on: .ownKey, engine: .appleOnDevice), "有網路、有金鑰時")
        XCTAssertEqual(OwnKeyNote.condition(on: .ownKey, engine: .openAI), "有網路、有金鑰時")
        XCTAssertEqual(OwnKeyNote.condition(on: .server, engine: .openAI), "有網路、有金鑰時")
        XCTAssertEqual(OwnKeyNote.condition(on: .server, engine: .appleOnDevice), "有網路時")
    }

    @MainActor
    func test改寫失敗在伺服器路線不提金鑰() {
        let failure = OpenAIClient.Failure.serverError(statusCode: 502)
        XCTAssertNil(TranscriptDetailView.serverRewriteFailure(failure, route: .ownKey))
        XCTAssertEqual(
            TranscriptDetailView.serverRewriteFailure(failure, route: .server),
            "改寫沒有成功，原本的稿子沒動，點數沒有扣。"
        )
        // 斷線時伺服器可能做完了，不能說沒扣。
        let lost = OpenAIClient.Failure.timedOut
        XCTAssertNil(TranscriptDetailView.serverRewriteFailure(lost, route: .server))
    }

    func test下次扣款寫這位訂戶的續訂價() {
        var subscription = PlusSubscription(
            transactionID: 1,
            originalID: 1,
            plan: .monthly,
            expiresAt: Date(),
            isTrial: false,
            jws: "假憑證"
        )
        let offer = PlusOffer(
            plan: .monthly,
            price: 390,
            displayPrice: "NT$390",
            period: PlusPeriod(value: 1, unit: .month),
            priceFormat: Decimal.FormatStyle.Currency(
                code: "TWD",
                locale: Locale(identifier: "en_US")
            )
        )
        XCTAssertNil(subscription.renewalPriceText(offers: [offer]))
        XCTAssertNil(subscription.prices(offers: [offer])[.monthly])

        subscription.renewal = PlusSubscription.Renewal(
            willAutoRenew: true,
            price: 390,
            currencyCode: "TWD"
        )
        XCTAssertEqual(subscription.renewalPriceText(offers: [offer]), "NT$390")

        subscription.renewal?.price = 290
        let text = subscription.renewalPriceText(offers: [offer])
        XCTAssertEqual(text?.contains("290"), true)
        XCTAssertEqual(subscription.prices(offers: [offer])[.monthly], text)
    }

    func test整理額度不夠時講下次什麼時候有() throws {
        let rules = try decoded(ServerStatusTests.free).rules
        let taipei = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let dates = PlusDates(timeZone: taipei)
        let next = Date(timeIntervalSince1970: 1_800_676_800)
        // 免費額度每月 1 日重算：2027 年 2 月 1 日，台北 0 點。
        let reset = Date(timeIntervalSince1970: 1_801_411_200)
        let free = TidyShortage(plan: .free, need: 3000, left: 1300, nextAt: reset)
        XCTAssertEqual(
            free.message(rules: rules, dates: dates),
            "這個月只剩 1,300 字可以整理。2 月 1 日又有 10,000 字。"
        )
        let plus = TidyShortage(plan: .plus, need: 17, left: 6, nextAt: next)
        XCTAssertEqual(
            plus.message(rules: rules, dates: dates),
            "點數不夠，1 月 23 日再給 600 點。"
        )
        XCTAssertEqual(plus.message(rules: nil, dates: dates), "點數不夠。")
    }
}

// MARK: - 材料

private extension PlusQuoteTests {
    func assertSaysNothing(_ quote: PlusQuote, line: UInt = #line) {
        XCTAssertNil(quote.points(for: .rewrite, text: draft), line: line)
        XCTAssertNil(quote.badge(nil), line: line)
        XCTAssertNil(quote.notice(costs: [nil]), line: line)
        XCTAssertNil(quote.monthlyNote, line: line)
        XCTAssertNil(quote.passageNote(nil), line: line)
        XCTAssertFalse(quote.needsPlan, line: line)
        XCTAssertTrue(quote.canAfford(nil), line: line)
        XCTAssertEqual(quote.spoken("知識文章", points: nil), "知識文章", line: line)
    }

    func makeQuote(
        _ json: String,
        route: AIRoute = .server,
        hasSubscription: Bool = false
    ) throws -> PlusQuote {
        let taipei = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        return try PlusQuote(
            route: route,
            status: decoded(json),
            hasSubscription: hasSubscription,
            dates: PlusDates(timeZone: taipei)
        )
    }

    func decoded(_ json: String) throws -> ServerStatus {
        try JSONDecoder().decode(ServerStatus.self, from: Data(json.utf8))
    }
}
