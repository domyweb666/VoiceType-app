@testable import MiSay
import XCTest

/// AI 走哪條路、換路之後同意要重問、錄音中不開付費頁。
/// 只准在模擬器跑：會改 App 的同意設定、刪掉測試用的金鑰，測完改回還沒問。
@MainActor
final class AIRouteTests: XCTestCase {
    private let suiteName = "AIRouteTests"
    private let settings = AppSettings.shared

    override func setUp() async throws {
        settings.resetAIConsent()
    }

    override func tearDown() async throws {
        settings.resetAIConsent()
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    // MARK: - 走哪條路

    func test正式版一律走伺服器_存過自己的金鑰那條也一樣() throws {
        let defaults = try makeDefaults()
        XCTAssertEqual(AIRoute.stored(in: defaults, isTestBuild: false), .server)
        AIRoute.ownKey.store(in: defaults)
        XCTAssertEqual(AIRoute.stored(in: defaults, isTestBuild: false), .server)
    }

    func test測試版預設用自己的金鑰_換了記得住_認不得的值回預設() throws {
        let defaults = try makeDefaults()
        XCTAssertEqual(AIRoute.stored(in: defaults, isTestBuild: true), .ownKey)
        AIRoute.server.store(in: defaults)
        XCTAssertEqual(AIRoute.stored(in: defaults, isTestBuild: true), .server)
        defaults.set("不認得", forKey: AIRoute.defaultsKey)
        XCTAssertEqual(AIRoute.stored(in: defaults, isTestBuild: true), .ownKey)
    }

    // MARK: - 同意

    func test同意記著是照哪條路問的_換路回到還沒問_換回來也要再問() throws {
        let defaults = try makeDefaults()
        let local = AppSettings(defaults: defaults)
        local.grantAIConsent()
        XCTAssertEqual(AIConsentRoute.remembered(in: defaults), .ownKey)
        AIConsentRoute.dropOutdatedConsent(for: .ownKey, settings: local, defaults: defaults)
        XCTAssertEqual(local.aiConsent, .granted, "沒換路不能重問")

        AIConsentRoute.dropOutdatedConsent(for: .server, settings: local, defaults: defaults)
        XCTAssertEqual(local.aiConsent, .notAsked)
        XCTAssertNil(local.aiConsentGrantedAt, "以前的篇不能跟著送")

        AIRoute.server.store(in: defaults)
        local.grantAIConsent()
        XCTAssertEqual(AIConsentRoute.remembered(in: defaults), .server)
        AIConsentRoute.dropOutdatedConsent(for: .ownKey, settings: local, defaults: defaults)
        XCTAssertEqual(local.aiConsent, .notAsked)
    }

    func test按過先不要的_換路照舊是不同意() throws {
        let defaults = try makeDefaults()
        let local = AppSettings(defaults: defaults)
        local.declineAIConsent()
        AIConsentRoute.dropOutdatedConsent(for: .server, settings: local, defaults: defaults)
        XCTAssertEqual(local.aiConsent, .declined)
    }

    func test走伺服器沒金鑰也要問_走自己的金鑰沒金鑰不問() throws {
        try APIKeyStore(.claude).delete()
        XCTAssertTrue(AIConsentRequest.isNeeded(on: .server))
        XCTAssertFalse(AIConsentRequest.isNeeded(on: .ownKey))
        settings.grantAIConsent()
        XCTAssertFalse(AIConsentRequest.isNeeded(on: .server))
    }

    func test同意頁_走伺服器講清楚先經過誰再給誰_自己的金鑰那條字不變() {
        let server = AIConsentSheet.recipientNote(for: .server)
        XCTAssertTrue(server.contains("先經過芋音伺服器，再送給 Anthropic 公司的 Claude"))
        XCTAssertFalse(server.contains("金鑰"))
        XCTAssertEqual(
            AIConsentSheet.recipientNote(for: .ownKey),
            "Anthropic 公司的 Claude。從這支手機直接送過去，用你自己的金鑰，費用也算在那把金鑰上。"
        )
        XCTAssertEqual(
            AIConsentSheet.audioNote(for: .ownKey),
            "錄音在手機上轉成文字，檔案不會送給 Claude。"
        )
        XCTAssertTrue(
            PrivacySettingsView.statusNote(.granted, route: .server).hasSuffix(server)
        )
    }

    func test走伺服器時設定裡的字不提金鑰() {
        let backup = BackupSection.lead(count: 3, unreadable: 0, route: .server)
        XCTAssertFalse(backup.contains("金鑰"))
        XCTAssertFalse(EraseAllDataSection.confirmNote(for: .server).contains("金鑰"))
        XCTAssertTrue(EraseAllDataSection.confirmNote(for: .ownKey).contains("金鑰和其他設定不會動"))
    }

    // MARK: - 開哪一張

    func test沒訂的開付費頁_訂了改開狀態_機型不行就說不行() {
        XCTAssertEqual(page(.plans), .paywall)
        XCTAssertEqual(page(.plans, isSubscribed: true), .status)
        XCTAssertEqual(page(.plans, canTranscribe: false), .unsupportedDevice)
        XCTAssertEqual(page(.plans, isSubscribed: true, canTranscribe: false), .status)
        XCTAssertEqual(page(.status, canTranscribe: false), .status)
    }

    func test錄音中只出那條字_沒有鈕() {
        XCTAssertEqual(PlusDeskStrip.recording.message, "正在錄音，錄完再看。")
        XCTAssertNil(PlusDeskStrip.recording.actionTitle)
        XCTAssertEqual(PlusDeskStrip.askReminder.actionTitle, "要，發通知給我")
    }

    private func page(
        _ request: PlusDeskRequest,
        isSubscribed: Bool = false,
        canTranscribe: Bool = true
    ) -> PlusDeskPage {
        PlusDeskPage(for: request, isSubscribed: isSubscribed, canTranscribe: canTranscribe)
    }

    private func makeDefaults() throws -> UserDefaults {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}
