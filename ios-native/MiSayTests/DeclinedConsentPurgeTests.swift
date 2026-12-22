@testable import MiSay
import XCTest

/// 2026-12-21 不同意的時間怎麼記，以及流水清錄音時真的照它走。
/// 只准在模擬器跑：會清掉文字稿資料夾、改 App 的同意設定、在留存資料夾放檔，測完清掉。
@MainActor
final class DeclinedConsentPurgeTests: XCTestCase {
    private let store = TranscriptStore()
    private let retained = RetainedRecordings()
    private let suiteName = "DeclinedConsentPurgeTests"
    private let declinedAtKey = "aiConsentDeclinedAt"
    private let monthAgo = Date().addingTimeInterval(-30 * 24 * 60 * 60)
    private var savedIDs: [UUID] = []

    override func setUp() async throws {
        AppSettings.shared.resetAIConsent()
        UserDefaults().removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: store.directoryURL())
        savedIDs = []
    }

    override func tearDown() async throws {
        AppSettings.shared.resetAIConsent()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            try? FileManager.default.removeItem(at: retained.url(for: id))
        }
        try? FileManager.default.removeItem(at: store.directoryURL())
    }

    // MARK: - 時間怎麼記

    func test不同意記時間_再按一次往後延_同意或重設就清掉() throws {
        let defaults = try makeDefaults()
        let settings = AppSettings(defaults: defaults)
        XCTAssertNil(settings.aiConsentDeclinedAt)
        settings.declineAIConsent(now: monthAgo)
        XCTAssertEqual(AppSettings(defaults: defaults).aiConsentDeclinedAt, monthAgo)

        let later = monthAgo.addingTimeInterval(60)
        settings.declineAIConsent(now: later)
        XCTAssertEqual(AppSettings(defaults: defaults).aiConsentDeclinedAt, later)

        settings.grantAIConsent()
        XCTAssertNil(settings.aiConsentDeclinedAt)
        XCTAssertNil(defaults.object(forKey: declinedAtKey))
        settings.declineAIConsent()
        settings.resetAIConsent()
        XCTAssertNil(settings.aiConsentDeclinedAt)
        XCTAssertNil(defaults.object(forKey: declinedAtKey))
    }

    func test舊資料沒有時間_從第一次看到起算_再開不往後延() throws {
        let defaults = try makeDefaults()
        defaults.set(AIConsent.declined.rawValue, forKey: AIConsent.defaultsKey)
        let first = AppSettings(defaults: defaults, now: monthAgo)
        XCTAssertEqual(first.aiConsentDeclinedAt, monthAgo)
        XCTAssertEqual(AppSettings(defaults: defaults).aiConsentDeclinedAt, monthAgo)
    }

    func test還沒問和同意的_打開不會記時間() throws {
        let defaults = try makeDefaults()
        for consent in [AIConsent.notAsked, .granted] {
            defaults.set(consent.rawValue, forKey: AIConsent.defaultsKey)
            XCTAssertNil(AppSettings(defaults: defaults).aiConsentDeclinedAt)
            XCTAssertNil(defaults.object(forKey: declinedAtKey))
        }
    }

    func test清除所有資料_時間一起清掉() throws {
        AppSettings.shared.declineAIConsent(now: monthAgo)
        XCTAssertNotNil(UserDefaults.standard.object(forKey: declinedAtKey))
        try EraseAllDataSection.eraseAll()
        XCTAssertNil(AppSettings.shared.aiConsentDeclinedAt)
        XCTAssertNil(UserDefaults.standard.object(forKey: declinedAtKey))
    }

    // MARK: - 流水真的照它清

    func test流水_不同意滿七天才清() async throws {
        let raw = try savedRaw()
        let queue = try makeQueue()
        await queue.processPending()
        XCTAssertTrue(retained.exists(for: raw.id), "還沒問")
        queue.settings.declineAIConsent()
        await queue.processPending()
        XCTAssertTrue(retained.exists(for: raw.id), "剛按先不要")
        queue.settings.declineAIConsent(now: monthAgo)
        await queue.processPending()
        XCTAssertFalse(retained.exists(for: raw.id))
    }

    func test流水_舊資料第一次打開不清() async throws {
        let raw = try savedRaw()
        try makeDefaults().set(AIConsent.declined.rawValue, forKey: AIConsent.defaultsKey)
        try await makeQueue().processPending()
        XCTAssertTrue(retained.exists(for: raw.id))
    }

    func test流水_改回同意後沒整理的不清() async throws {
        let raw = try savedRaw()
        let queue = try makeQueue()
        queue.settings.declineAIConsent(now: monthAgo)
        queue.settings.grantAIConsent()
        await queue.processPending()
        XCTAssertTrue(retained.exists(for: raw.id))
    }

    func test流水_一直留著和重新轉錄中的不清() async throws {
        let raw = try savedRaw()
        let queue = try makeQueue()
        queue.settings.declineAIConsent(now: monthAgo)
        queue.settings.keepsRecordingsForever = true
        await queue.processPending()
        XCTAssertTrue(retained.exists(for: raw.id))
        queue.settings.keepsRecordingsForever = false
        queue.inFlight = [raw.id.uuidString]
        await queue.processPending()
        XCTAssertTrue(retained.exists(for: raw.id))
    }

    func test流水_存檔一時讀不到_什麼都不清() async throws {
        let raw = try savedRaw()
        let file = try store.fileURL(for: raw.id)
        try setPermissions(0, of: file)
        defer { try? setPermissions(0o600, of: file) }
        let queue = try makeQueue()
        queue.settings.declineAIConsent(now: monthAgo)
        await queue.processPending()
        XCTAssertTrue(retained.exists(for: raw.id))
    }
}

// MARK: - 工具

private extension DeclinedConsentPurgeTests {
    func makeDefaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    /// 別的測試留下的待轉錄不碰，只看清理那一步。
    func makeQueue() throws -> TranscriptionQueue {
        let queue = try TranscriptionQueue(settings: AppSettings(defaults: makeDefaults()))
        queue.refusedRecordings = try Set(PendingRecordings().list().map(\.id))
        return queue
    }

    /// 一個月前存好的口語稿，錄音還留著。
    func savedRaw() throws -> Transcript {
        let raw = Transcript(
            createdAt: monthAgo,
            durationSeconds: 60,
            rawText: "口語稿。",
            updatedAt: monthAgo
        )
        try store.save(raw)
        savedIDs.append(raw.id)
        try Data(repeating: 0, count: 44).write(to: retained.url(for: raw.id))
        return raw
    }

    func setPermissions(_ mode: Int, of file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
    }
}
