@testable import MiSay
import XCTest

/// 更新提示：什麼時候查、什麼時候跳、新功能頁給誰看。用自己的 UserDefaults 和假的回應，不連網。
@MainActor
final class UpdateNoticeModelTests: XCTestCase {
    private enum Offline: Error {
        case noNetwork
    }

    private let suiteName = "UpdateNoticeModelTests"
    /// 2026-12-20 12:00（台北）
    private let noon = Date(timeIntervalSince1970: 1_797_739_200)
    private let hour: TimeInterval = 3600

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func emptyDefaults() throws -> UserDefaults {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    private func taipei() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        return calendar
    }

    /// 同一份 defaults 再做一個，就是「再打開一次 App」。
    private func makeModel(
        _ defaults: UserDefaults,
        current: String = "1.2.0",
        contents: [String: [String]] = [:],
        fetch: @escaping StoreLookup.Fetch = { _ in throw Offline.noNetwork }
    ) -> UpdateNoticeModel {
        UpdateNoticeModel(
            config: UpdateNoticeConfig(
                appName: "測試",
                bundleID: "org.example.app",
                country: "tw",
                keyPrefix: "test",
                currentVersion: current
            ),
            defaults: defaults,
            contents: contents,
            fetch: fetch
        )
    }

    private func store(has version: String) -> StoreLookup.Fetch {
        let json = #"{"resultCount":1,"results":[{"version":"\#(version)","trackId":42}]}"#
        return { request in
            let url = try XCTUnwrap(request.url)
            let response = try XCTUnwrap(HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            ))
            return (Data(json.utf8), response)
        }
    }

    func test有新版本就跳_看過之後同一版不再跳() async throws {
        let defaults = try emptyDefaults()
        let calendar = try taipei()
        let model = makeModel(defaults, fetch: store(has: "1.10.0"))
        await model.checkForUpdate(now: noon, calendar: calendar)
        let notice = try XCTUnwrap(model.visibleNotice)
        XCTAssertEqual(notice.version, "1.10.0")
        model.noticeShown(notice)
        model.dismissNotice()
        XCTAssertNil(model.visibleNotice)

        let tomorrow = noon.addingTimeInterval(24 * hour)
        let sameVersion = makeModel(defaults, fetch: store(has: "1.10.0"))
        await sameVersion.checkForUpdate(now: tomorrow, calendar: calendar)
        XCTAssertNil(sameVersion.visibleNotice)

        let dayAfter = noon.addingTimeInterval(48 * hour)
        let newer = makeModel(defaults, fetch: store(has: "1.10.1"))
        await newer.checkForUpdate(now: dayAfter, calendar: calendar)
        XCTAssertEqual(newer.visibleNotice?.version, "1.10.1")
    }

    func test一天只查一次_查失敗也算_過了半夜才再查() async throws {
        let defaults = try emptyDefaults()
        let calendar = try taipei()
        await makeModel(defaults).checkForUpdate(now: noon, calendar: calendar)

        let sameDay = makeModel(defaults, fetch: store(has: "2.0"))
        await sameDay.checkForUpdate(now: noon.addingTimeInterval(11 * hour), calendar: calendar)
        XCTAssertNil(sameDay.visibleNotice)

        let nextDay = makeModel(defaults, fetch: store(has: "2.0"))
        await nextDay.checkForUpdate(now: noon.addingTimeInterval(13 * hour), calendar: calendar)
        XCTAssertNotNil(nextDay.visibleNotice)
    }

    func test一樣或比較舊的版本不跳() {
        for latest in ["1.2", "1.2.0", "1.1.9", "看不懂"] {
            XCTAssertFalse(
                UpdateNoticeModel.shouldPrompt(latest: latest, current: "1.2.0", prompted: nil),
                latest
            )
        }
    }

    func test產品更新關掉就不查不跳_而且記得住() async throws {
        let defaults = try emptyDefaults()
        let model = makeModel(defaults, fetch: store(has: "2.0"))
        XCTAssertTrue(model.isEnabled)
        model.isEnabled = false
        try await model.checkForUpdate(now: noon, calendar: taipei())
        XCTAssertNil(model.visibleNotice)
        XCTAssertNil(UpdateNoticeRecords(defaults: defaults, keyPrefix: "test").lastCheckedAt)
        XCTAssertFalse(makeModel(defaults).isEnabled)
    }

    func test更新後第一次打開看得到新功能_看過就不再出現() throws {
        let defaults = try emptyDefaults()
        makeModel(defaults, current: "1.1").launch { false }
        let contents = ["1.2.0": ["一件新的事"]]

        // 還沒顯示就被關掉：下次照樣有。
        let interrupted = makeModel(defaults, contents: contents)
        interrupted.launch { false }
        XCTAssertNotNil(interrupted.whatsNew)

        let updated = makeModel(defaults, contents: contents)
        updated.launch { false }
        XCTAssertEqual(updated.whatsNew?.items, ["一件新的事"])
        updated.whatsNewShown()

        let reopened = makeModel(defaults, contents: contents)
        reopened.launch { false }
        XCTAssertNil(reopened.whatsNew)
    }

    func test全新安裝不顯示新功能_舊使用者第一次有這個模組要顯示() throws {
        let contents = ["1.2.0": ["一件新的事"]]
        let defaults = try emptyDefaults()
        let fresh = makeModel(defaults, contents: contents)
        fresh.launch { false }
        XCTAssertNil(fresh.whatsNew)
        // 之後用過了，也不會回頭被當成舊使用者。
        let secondOpen = makeModel(defaults, contents: contents)
        secondOpen.launch { true }
        XCTAssertNil(secondOpen.whatsNew)

        let existing = try makeModel(emptyDefaults(), contents: contents)
        existing.launch { true }
        XCTAssertNotNil(existing.whatsNew)
    }

    func test這一版沒寫字或寫成空的就不顯示() throws {
        for contents in [[:], ["1.2.0": []]] as [[String: [String]]] {
            let model = try makeModel(emptyDefaults(), contents: contents)
            model.launch { true }
            XCTAssertNil(model.whatsNew)
        }
    }

    func test模擬有新版本不記成提示過() throws {
        let defaults = try emptyDefaults()
        let model = makeModel(defaults)
        model.simulateNewVersion()
        let notice = try XCTUnwrap(model.visibleNotice)
        XCTAssertEqual(notice.version, "1.2.1")
        XCTAssertNotNil(notice.storeURL)
        model.noticeShown(notice)
        XCTAssertNil(UpdateNoticeRecords(defaults: defaults, keyPrefix: "test").promptedVersion)
    }

    func test模擬剛更新完_提示等新功能頁收掉才出現() throws {
        let model = try makeModel(emptyDefaults())
        model.simulateNewVersion()
        model.simulateJustUpdated()
        XCTAssertEqual(model.whatsNew?.items, WhatsNewContent.sample)
        XCTAssertNil(model.visibleNotice)
        model.dismissWhatsNew()
        XCTAssertNotNil(model.visibleNotice)
    }

    func test清除紀錄_開關不動() throws {
        let defaults = try emptyDefaults()
        let model = makeModel(defaults)
        model.isEnabled = false
        let records = UpdateNoticeRecords(defaults: defaults, keyPrefix: "test")
        records.lastCheckedAt = noon
        records.promptedVersion = "1.3"
        records.lastOpenedVersion = "1.2.0"
        model.clearRecords()
        XCTAssertNil(records.lastCheckedAt)
        XCTAssertNil(records.promptedVersion)
        XCTAssertNil(records.lastOpenedVersion)
        XCTAssertFalse(records.isEnabled)
    }
}
