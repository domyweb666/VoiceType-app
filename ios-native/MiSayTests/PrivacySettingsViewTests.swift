@testable import MiSay
import XCTest

/// 2026-12-22 設定 → 關於 → 隱私：收回同意的入口（審核指南 5.1.1(ii)）。
/// 只准在模擬器跑：會改 App 的同意設定，測完改回還沒問。
@MainActor
final class PrivacySettingsViewTests: XCTestCase {
    private let settings = AppSettings.shared

    override func setUp() async throws {
        settings.resetAIConsent()
    }

    override func tearDown() async throws {
        settings.resetAIConsent()
    }

    func test三種狀態各說各的_同意的人看得到送了什麼() {
        let granted = PrivacySettingsView.statusNote(.granted)
        XCTAssertTrue(granted.hasPrefix(PrivacySettingsView.grantedNote))
        XCTAssertTrue(granted.contains(AIConsentSheet.sentNote))
        XCTAssertTrue(granted.hasSuffix(AIConsentSheet.recipientNote), "也看得到經過誰")
        XCTAssertFalse(granted.contains("錄音時"), "錄音中什麼都不送")
        XCTAssertEqual(
            PrivacySettingsView.statusNote(.declined),
            PrivacySettingsView.declinedNote
        )
        XCTAssertEqual(
            PrivacySettingsView.statusNote(.notAsked),
            PrivacySettingsView.notAskedNote
        )
    }

    func test只有同意的人底下寫收回會怎樣_其他人寫之後會再問() {
        XCTAssertEqual(PrivacySettingsView.footnote(.granted), PrivacySettingsView.withdrawNote)
        XCTAssertEqual(PrivacySettingsView.footnote(.declined), PrivacySettingsView.askAgainNote)
        XCTAssertEqual(PrivacySettingsView.footnote(.notAsked), PrivacySettingsView.askAgainNote)
    }

    func test收回同意走的那個方法_收回後是不同意而且記了時間() {
        settings.grantAIConsent()
        XCTAssertEqual(settings.aiConsent, .granted)

        settings.declineAIConsent()

        XCTAssertEqual(settings.aiConsent, .declined)
        XCTAssertNil(settings.aiConsentGrantedAt)
        XCTAssertNotNil(settings.aiConsentDeclinedAt)
        XCTAssertEqual(AIConsent.stored(), .declined)
    }
}
