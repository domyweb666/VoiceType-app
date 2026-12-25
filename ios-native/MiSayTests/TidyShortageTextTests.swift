@testable import MiSay
import XCTest

/// 額度不夠時結果畫面與文字稿頁寫什麼。數字、日期都要是給進去的那份，沒有就不寫那句。
@MainActor
final class TidyShortageTextTests: XCTestCase {
    private let dates = PlusDates(timeZone: TimeZone(identifier: "Asia/Taipei") ?? .current)
    /// `ServerStatusTests.free` 的 `resets_at`。
    private let nextAt = Date(timeIntervalSince1970: 1_798_387_200)

    func testPlus點數不夠_一個字都沒整理() throws {
        let text = try TidyShortageText(
            shortage(.plus, need: 17, left: 6, untidied: 5000),
            status: decoded(ServerStatusTests.monthly),
            dates: dates
        )
        XCTAssertEqual(text.title, "點數不夠整理這篇")
        XCTAssertEqual(text.lead, "錄音轉的字都在，這篇先留口語稿。整理要 17 點，現在有 6 點。")
        let day = dates.monthDay(nextAt)
        XCTAssertEqual(text.refill, "\(day)再給 800 點。到時候打開這篇，按「整理這篇」就好。")
        XCTAssertEqual(text.openTitle, "打開口語稿")
        XCTAssertFalse(text.offersPlans)
    }

    func test免費用完_整理到一半() throws {
        let text = try TidyShortageText(
            shortage(.free, need: 500, left: 0, tidied: 2500, untidied: 500),
            status: decoded(ServerStatusTests.free),
            dates: dates
        )
        XCTAssertEqual(text.title, "這週的免費整理用完了")
        XCTAssertEqual(text.lead, "錄音轉的字都在。前 2,500 字整理好了，後面約 500 字先留口語稿。")
        XCTAssertEqual(text.refill, "下週一（\(dates.monthDay(nextAt))）又有 2,500 字。")
        XCTAssertEqual(text.openTitle, "打開這篇")
        XCTAssertTrue(text.offersPlans)
    }

    func test免費用完_一個字都沒整理() throws {
        let text = try TidyShortageText(
            shortage(.free, need: 3000, left: 0, untidied: 3000),
            status: decoded(ServerStatusTests.free),
            dates: dates
        )
        XCTAssertEqual(text.lead, "錄音轉的字都在，這篇先留口語稿。")
        XCTAssertEqual(text.openTitle, "打開這篇")
        XCTAssertTrue(text.offersPlans)
    }

    func test沒讀到的不寫() throws {
        let noNumbers = TidyShortage(plan: .plus, need: nil, left: nil, nextAt: nil)
        let status = try decoded(ServerStatusTests.monthly)
        let text = TidyShortageText(noNumbers, status: status, dates: dates)
        XCTAssertEqual(text.lead, "錄音轉的字都在，這篇先留口語稿。")
        XCTAssertNil(text.refill)
        for plan in [TidyShortage.Plan.plus, .free] {
            let offline = shortage(plan, need: 17, left: 6, untidied: 5000)
            XCTAssertNil(TidyShortageText(offline, status: nil, dates: dates).refill)
        }
    }

    func test在編輯頁錄的_講字在哪_首頁錄的不講() {
        XCTAssertNil(
            RecordingResultView.shortagePlace(isInEditor: false, isMerged: false, isWaiting: false)
        )
        XCTAssertEqual(
            RecordingResultView.shortagePlace(isInEditor: true, isMerged: true, isWaiting: false),
            "剛才錄的已經放回文稿裡。"
        )
        XCTAssertEqual(
            RecordingResultView.shortagePlace(isInEditor: true, isMerged: false, isWaiting: true),
            "口語稿等一下會放回文稿裡。"
        )
        XCTAssertEqual(
            RecordingResultView.shortagePlace(isInEditor: true, isMerged: false, isWaiting: false),
            "放不回原本那篇，另外存成一篇，在文字稿清單裡。"
        )
    }

    func test文字稿頁那條_整理中與失敗先講_再講還有幾字沒整理() {
        XCTAssertEqual(kind(), .untidied(1500))
        XCTAssertEqual(kind(isPolishing: true), .polishing)
        XCTAssertEqual(kind(polishFailed: true), .polishFailed)
        XCTAssertEqual(kind(untidied: 0), .possiblyMissing([1]))
        XCTAssertEqual(TranscriptStatusStrip.untidiedMessage(1500), "後面約 1,500 字先留口語稿。")
    }

    func test金鑰提示_走伺服器時講清楚是OpenAI的() {
        XCTAssertEqual(
            RecordingResultView.failedStatus(for: .invalidAPIKey(statusCode: 401), route: .server),
            .transcriptionFailed(reason: "OpenAI 金鑰沒有用，到設定換一把。", needsNewKey: true)
        )
        XCTAssertEqual(
            RecordingResultView.failedStatus(for: .invalidAPIKey(statusCode: 401), route: .ownKey),
            .transcriptionFailed(reason: "金鑰沒有用，到設定換一把。", needsNewKey: true)
        )
        XCTAssertEqual(
            RecordingResultView.noAPIKeyMessage(on: .server),
            "設定 OpenAI 金鑰後會自動整理。"
        )
        XCTAssertEqual(RecordingResultView.noAPIKeyMessage(on: .ownKey), "設定金鑰後會自動整理。")
    }

    private func shortage(
        _ plan: TidyShortage.Plan,
        need: Int,
        left: Int,
        tidied: Int = 0,
        untidied: Int
    ) -> TidyShortage {
        var shortage = TidyShortage(plan: plan, need: need, left: left, nextAt: nextAt)
        shortage.tidiedCharacters = tidied
        shortage.untidiedCharacters = untidied
        return shortage
    }

    private func kind(
        isPolishing: Bool = false,
        polishFailed: Bool = false,
        untidied: Int = 1500
    ) -> TranscriptStatusStrip.Kind {
        TranscriptStatusStrip.kind(
            isPolishing: isPolishing,
            polishFailed: polishFailed,
            saveFailed: false,
            untidied: untidied,
            possiblyMissing: [1]
        )
    }

    private func decoded(_ json: String) throws -> ServerStatus {
        try JSONDecoder().decode(ServerStatus.self, from: Data(json.utf8))
    }
}
