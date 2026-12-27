@testable import MiSay
import XCTest

/// AI 一律走芋音伺服器、以前同意直接送 Claude 的要重問、錄音中不開付費頁。
/// 只准在模擬器跑：會改 App 的同意設定，測完改回還沒問。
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

    func test一律走伺服器_以前在設定選過自己的金鑰也一樣() {
        // 舊版測試區把選的路線存在這裡。
        let oldKey = "aiRoute"
        let previous = UserDefaults.standard.string(forKey: oldKey)
        defer { UserDefaults.standard.set(previous, forKey: oldKey) }
        UserDefaults.standard.set(AIRoute.ownKey.rawValue, forKey: oldKey)
        XCTAssertEqual(AIRoute.stored(), .server)
        XCTAssertEqual(Polisher().currentRoute, .server)
        XCTAssertEqual(PlusStore.shared.route, .server)
    }

    // MARK: - 同意

    func test以前同意直接送Claude的_沒記過或記著自己的金鑰_都回到還沒問() throws {
        for remembered in [nil, AIRoute.ownKey] {
            let defaults = try makeDefaults()
            let local = AppSettings(defaults: defaults)
            local.grantAIConsent()
            defaults.set(remembered?.rawValue, forKey: AIConsentRoute.defaultsKey)

            AIConsentRoute.dropOutdatedConsent(for: .server, settings: local, defaults: defaults)
            XCTAssertEqual(local.aiConsent, .notAsked)
            XCTAssertNil(local.aiConsentGrantedAt, "以前的篇不能跟著送")
        }
    }

    func test同意過經過芋音伺服器的_不重問() throws {
        let defaults = try makeDefaults()
        let local = AppSettings(defaults: defaults)
        local.grantAIConsent()
        XCTAssertEqual(AIConsentRoute.remembered(in: defaults), .server)
        AIConsentRoute.dropOutdatedConsent(for: .server, settings: local, defaults: defaults)
        XCTAssertEqual(local.aiConsent, .granted)
    }

    func test按過先不要的_換路照舊是不同意() throws {
        let defaults = try makeDefaults()
        let local = AppSettings(defaults: defaults)
        local.declineAIConsent()
        AIConsentRoute.dropOutdatedConsent(for: .server, settings: local, defaults: defaults)
        XCTAssertEqual(local.aiConsent, .declined)
    }

    func test同意頁講清楚先經過誰再給誰() {
        let recipient = AIConsentSheet.recipientNote
        XCTAssertTrue(recipient.contains("先經過芋音伺服器，再送給 Anthropic 公司的 Claude"))
        // 半頁那段不點開細節也要講到：審核看的是按同意之前看得到的字。
        for fact in ["芋音伺服器", "Anthropic 公司的 Claude", "錄音留在手機裡"] {
            XCTAssertTrue(AIConsentSheet.summary.contains(fact), fact)
        }
        XCTAssertTrue(AIConsentSheet.agreeTitle.contains("同意"))
    }

    func test畫面上的字不提金鑰() {
        let notes = [
            AIConsentSheet.summary,
            AIConsentSheet.recipientNote,
            AIConsentSheet.audioNote,
            BackupSection.lead(count: 3, unreadable: 0),
            EraseAllDataSection.confirmNote,
        ]
        for note in notes {
            XCTAssertFalse(note.contains("金鑰"), note)
        }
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
