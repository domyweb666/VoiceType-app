@testable import MiSay
import XCTest

/// 付費頁的錢：每種方案 × 能不能試用 × 選了沒，鈕上面兩行、鈕、時間軸各寫什麼。
/// 日期照說明.md 的範例：12 月 20 日開始。
final class PaywallTextTests: XCTestCase {
    private let taipei = TimeZone(identifier: "Asia/Taipei") ?? .current
    private let week = PlusPeriod(value: 7, unit: .day)

    // MARK: - 可以試用

    func test能試用_還沒選() throws {
        let text = try makeText(trial: week)
        XCTAssertEqual(text.chargeLine, "12 月 27 日扣月繳 NT$390 或年繳 NT$2,990")
        XCTAssertEqual(text.cancelLine, "12 月 25 日以前取消，就不扣款。")
        XCTAssertEqual(text.buttonTitle, "先選月繳或年繳")
        XCTAssertNil(text.selectedOffer)
        XCTAssertEqual(
            try steps(text),
            [
                "今天｜7 天免費試用，不扣款。\n送 180 點，可整理 3 小時。",
                "12 月 24 日｜芋音提醒你快到期了。",
                "12 月 27 日｜第一次扣款，自動續訂。",
            ]
        )
    }

    func test能試用_選月繳() throws {
        let text = try makeText(selected: .monthly, trial: week)
        XCTAssertEqual(text.chargeLine, "12 月 27 日扣 NT$390，之後每月自動續訂")
        XCTAssertEqual(text.cancelLine, "12 月 25 日以前取消，就不扣款。")
        XCTAssertEqual(text.buttonTitle, "開始 7 天試用")
        XCTAssertEqual(try steps(text).last, "12 月 27 日｜第一次扣款，每月續訂。")
    }

    func test能試用_選年繳() throws {
        let text = try makeText(selected: .yearly, trial: week)
        XCTAssertEqual(text.chargeLine, "12 月 27 日扣 NT$2,990，之後每年自動續訂")
        XCTAssertEqual(text.cancelLine, "12 月 25 日以前取消，就不扣款。")
        XCTAssertEqual(text.buttonTitle, "開始 7 天試用")
        XCTAssertEqual(try steps(text).last, "12 月 27 日｜第一次扣款，每年續訂。")
    }

    // MARK: - 用過試用：今天就扣

    func test不能試用_還沒選() throws {
        let text = try makeText(trial: nil)
        XCTAssertEqual(text.chargeLine, "今天扣月繳 NT$390 或年繳 NT$2,990")
        XCTAssertEqual(text.cancelLine, "到期前兩天取消，就不扣下一期。")
        XCTAssertEqual(text.buttonTitle, "先選月繳或年繳")
        XCTAssertEqual(
            try steps(text),
            [
                "今天｜付款後直接開始用。",
                "到期那天｜自動續訂，扣下一期。",
                "想停的時候｜已經付的那一期可以用完。",
            ]
        )
        // 「到期前兩天」是寫死的字，跟算日期的那個數字要一樣。
        XCTAssertEqual(PlusDates.cancelLeadDays, 2)
    }

    func test不能試用_選月繳() throws {
        let text = try makeText(selected: .monthly, trial: nil)
        XCTAssertEqual(text.chargeLine, "今天扣 NT$390，之後每月自動續訂")
        XCTAssertEqual(text.cancelLine, "1 月 18 日以前取消，就不扣下一期。")
        XCTAssertEqual(text.buttonTitle, "訂閱月繳")
        XCTAssertEqual(try steps(text)[1], "每月 20 日｜自動續訂，扣下一期。")
    }

    func test不能試用_選年繳() throws {
        let text = try makeText(selected: .yearly, trial: nil)
        XCTAssertEqual(text.chargeLine, "今天扣 NT$2,990，之後每年自動續訂")
        XCTAssertEqual(text.cancelLine, "2027 年 12 月 18 日以前取消，就不扣下一期。")
        XCTAssertEqual(text.buttonTitle, "訂閱年繳")
        XCTAssertEqual(try steps(text)[1], "每年 12 月 20 日｜自動續訂，扣下一期。")
    }

    func test不能試用的整頁沒有試用兩個字() throws {
        for plan in [nil, PlusPlan.monthly, .yearly] {
            let text = try makeText(selected: plan, trial: nil)
            let all = try steps(text) + [text.spokenLines, text.buttonTitle]
            XCTAssertFalse(all.joined().contains("試用"))
        }
    }

    // MARK: - 奇怪的情況也不能寫錯錢

    func test只有一個方案能試用_選之前不講哪天扣_選了各講各的() throws {
        let offers = [offer(.monthly, trial: week), offer(.yearly, trial: nil)]
        let unselected = try makeText(offers: offers)
        XCTAssertNil(unselected.chargeLine)
        XCTAssertNil(unselected.cancelLine)
        XCTAssertEqual(try steps(unselected), [])
        XCTAssertEqual(
            try makeText(offers: offers, selected: .yearly).chargeLine,
            "今天扣 NT$2,990，之後每年自動續訂"
        )
        XCTAssertEqual(
            try makeText(offers: offers, selected: .monthly).chargeLine,
            "12 月 27 日扣 NT$390，之後每月自動續訂"
        )
    }

    func test試用很短_不說會提醒_也不叫人在過去的日子取消() throws {
        let oneDay = PlusPeriod(value: 1, unit: .day)
        let text = try makeText(selected: .monthly, trial: oneDay)
        XCTAssertEqual(text.chargeLine, "12 月 21 日扣 NT$390，之後每月自動續訂")
        XCTAssertNil(text.cancelLine)
        XCTAssertEqual(try steps(text).count, 2)
    }

    func test讀不到價格什麼都不寫() throws {
        let text = try makeText(offers: [], selected: .yearly)
        XCTAssertNil(text.chargeLine)
        XCTAssertNil(text.cancelLine)
        XCTAssertEqual(try steps(text), [])
        XCTAssertEqual(text.buttonTitle, PaywallText.choosePlan)
    }

    func test省幾成只寫在年繳_省不到就整句不出現() throws {
        let text = try makeText(trial: week)
        XCTAssertEqual(text.offers.map(text.note), [nil, "每月約 NT$249，省 36%"])
        let samePrice = PlusOffer(
            plan: .yearly,
            price: 4680,
            displayPrice: "NT$4,680",
            period: PlusPeriod(value: 1, unit: .year),
            perMonthText: "NT$390"
        )
        let noSaving = try makeText(offers: [offer(.monthly, trial: nil), samePrice])
        XCTAssertNil(noSaving.note(for: samePrice))
    }

    // MARK: - 能不能賣

    func test已經訂閱_不管其他讀到什麼都不賣() {
        for hasOffers in [true, false] {
            for isLoading in [true, false] {
                XCTAssertEqual(
                    PaywallStage.current(
                        isSubscribed: true,
                        isLoading: isLoading,
                        hasOffers: hasOffers,
                        hasRules: true
                    ),
                    .subscribed
                )
            }
        }
    }

    func test價格和點數都讀到才賣() {
        XCTAssertEqual(stage(isLoading: true, hasOffers: true, hasRules: true), .loading)
        XCTAssertEqual(stage(hasOffers: false, hasRules: true), .noPrice)
        XCTAssertEqual(stage(hasOffers: false, hasRules: false), .noPrice)
        XCTAssertEqual(stage(hasOffers: true, hasRules: false), .noRules)
        XCTAssertEqual(stage(hasOffers: true, hasRules: true), .selling)
    }

    func test自己取消不講話_買不成分網路和其他() {
        XCTAssertNil(PlusNotice(purchase: .cancelled))
        XCTAssertNil(PlusNotice(purchase: .bought))
        XCTAssertNil(PlusNotice(purchase: .termsChanged))
        XCTAssertEqual(PlusNotice(purchase: .failed(isOffline: true)), .purchaseOffline)
        XCTAssertEqual(PlusNotice(purchase: .failed(isOffline: false)), .purchaseFailed)
        XCTAssertEqual(PlusNotice(purchase: .pending), .waitingForFamily)
        XCTAssertNil(PlusNotice(restore: .nothing))
        XCTAssertNil(PlusNotice(restore: .cancelled))
        XCTAssertEqual(PlusNotice(restore: .found), .restored)
        XCTAssertEqual(PlusNotice(restore: .offline), .restoreOffline)
    }

    // MARK: - 材料

    private func stage(
        isLoading: Bool = false,
        hasOffers: Bool,
        hasRules: Bool
    ) -> PaywallStage {
        PaywallStage.current(
            isSubscribed: false,
            isLoading: isLoading,
            hasOffers: hasOffers,
            hasRules: hasRules
        )
    }

    private func makeText(selected: PlusPlan? = nil, trial: PlusPeriod?) throws -> PaywallText {
        try makeText(
            offers: [offer(.monthly, trial: trial), offer(.yearly, trial: trial)],
            selected: selected
        )
    }

    private func makeText(
        offers: [PlusOffer],
        selected: PlusPlan? = nil
    ) throws -> PaywallText {
        let dates = PlusDates(timeZone: taipei)
        let start = DateComponents(year: 2026, month: 12, day: 20, hour: 15)
        return try PaywallText(
            offers: offers,
            selectedPlan: selected,
            now: XCTUnwrap(dates.calendar.date(from: start)),
            dates: dates
        )
    }

    private func offer(_ plan: PlusPlan, trial: PlusPeriod?) -> PlusOffer {
        switch plan {
        case .monthly:
            PlusOffer(
                plan: plan,
                price: 390,
                displayPrice: "NT$390",
                period: PlusPeriod(value: 1, unit: .month),
                trial: trial
            )
        case .yearly:
            PlusOffer(
                plan: plan,
                price: 2990,
                displayPrice: "NT$2,990",
                period: PlusPeriod(value: 1, unit: .year),
                perMonthText: "NT$249",
                trial: trial
            )
        }
    }

    private func steps(_ text: PaywallText) throws -> [String] {
        let status = try JSONDecoder().decode(
            ServerStatus.self,
            from: Data(ServerStatusTests.free.utf8)
        )
        return text.steps(rules: status.rules).map { "\($0.title)｜\($0.detail)" }
    }
}
