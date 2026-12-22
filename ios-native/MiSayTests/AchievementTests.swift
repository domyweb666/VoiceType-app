@testable import MiSay
import XCTest

/// 成就引擎（`Achievement.swift`）與芋音的清單（`MiSayAchievements`）。
/// 每個測試用自己的 UserDefaults，不碰 App 的那份。
final class AchievementTests: XCTestCase {
    private let suite = "AchievementTests"
    /// 套件名不是 App 自己的 id，不會是 nil；真的拿不到才退回 standard（只在測試裡）。
    private var defaults: UserDefaults {
        UserDefaults(suiteName: suite) ?? .standard
    }

    override func setUp() {
        super.setUp()
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private let list = [
        Achievement(id: "a", title: "甲", detail: "", systemImage: "star", metric: "n", goal: 1),
        Achievement(id: "b", title: "乙", detail: "", systemImage: "star", metric: "n", goal: 5),
        Achievement(id: "c", title: "丙", detail: "", systemImage: "star", metric: "m", goal: 2),
    ]

    func test到了目標才解鎖只回報這次新解鎖的() {
        let ledger = AchievementLedger(defaults: defaults)
        XCTAssertFalse(ledger.hasStarted)

        XCTAssertEqual(ledger.record(["n": 0], in: list), [])
        XCTAssertTrue(ledger.hasStarted, "算過一次就算開始了，之後才不會把舊的當一口氣解鎖")
        XCTAssertEqual(ledger.record(["n": 1], in: list).map(\.id), ["a"])
        XCTAssertEqual(ledger.record(["n": 6, "m": 2], in: list).map(\.id), ["b", "c"])
        XCTAssertEqual(ledger.record(["n": 6, "m": 2], in: list), [], "解鎖過的不再回報")
    }

    func test數字變少不收回解鎖日子照第一次() {
        let ledger = AchievementLedger(defaults: defaults)
        let first = Date(timeIntervalSince1970: 1_000_000)
        ledger.record(["n": 5], in: list, now: first)
        ledger.record(["n": 9], in: list, now: first.addingTimeInterval(86400))

        let progress = ledger.progress(["n": 0], in: list)
        XCTAssertEqual(progress.map(\.isUnlocked), [true, true, false])
        XCTAssertEqual(progress[0].unlockedAt, first)
        XCTAssertEqual(progress[0].fraction, 1)
    }

    func test進度條比例不超過一() {
        let ledger = AchievementLedger(defaults: defaults)
        let progress = ledger.progress(["n": 2, "m": 1], in: list)
        XCTAssertEqual(progress[1].fraction, 0.4, accuracy: 0.0001)
        XCTAssertEqual(progress[2].fraction, 0.5, accuracy: 0.0001)
    }

    func test清掉之後重新開始() {
        let ledger = AchievementLedger(defaults: defaults)
        ledger.record(["n": 1], in: list)
        ledger.reset()
        XCTAssertFalse(ledger.hasStarted)
        XCTAssertEqual(ledger.unlockedDates(), [:])
    }

    func test錄音的日子加起來算_中間隔幾天都算_同一天算一次() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(
            year: 2026,
            month: 12,
            day: 1,
            hour: 9
        )))
        let days = [0, 0, 1, 2, 5, 6].map { start.addingTimeInterval(Double($0) * 86400) }

        XCTAssertEqual(AchievementDays.count(of: days, calendar: calendar), 5)
        XCTAssertEqual(AchievementDays.count(of: [], calendar: calendar), 0)
    }

    func test芋音只算講出來的篇() {
        let spoken = Transcript(durationSeconds: 125, rawText: "我們 開始")
        let written = Transcript(durationSeconds: 0, rawText: "", draftText: "自己打的字")

        let metrics = MiSayAchievements.metrics(from: [spoken, written])

        XCTAssertEqual(metrics[MiSayAchievements.Metric.recordings], 1)
        XCTAssertEqual(metrics[MiSayAchievements.Metric.spokenMinutes], 2)
        XCTAssertEqual(metrics[MiSayAchievements.Metric.spokenCharacters], 4)
        XCTAssertEqual(metrics[MiSayAchievements.Metric.recordedDays], 1)
    }

    func test補錄那天也算有錄音的日子() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var spoken = Transcript(createdAt: start, durationSeconds: 10, rawText: "第一段")
        spoken.mergedRecordings = [
            MergedRecording(id: UUID(), mergedAt: start.addingTimeInterval(86400 * 3)),
        ]

        let metrics = MiSayAchievements.metrics(from: [spoken])

        XCTAssertEqual(metrics[MiSayAchievements.Metric.recordedDays], 2)
    }

    func test芋音清單的身分不重複數字都有人算() {
        let ids = MiSayAchievements.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        let metrics = Set(MiSayAchievements.metrics(from: []).keys)
        for achievement in MiSayAchievements.all {
            XCTAssertTrue(metrics.contains(achievement.metric), achievement.id)
        }
    }

    func test解鎖提示一個講名字多個講總數() {
        XCTAssertNil(AchievementToast.message(for: []))
        XCTAssertEqual(AchievementToast.message(for: [list[0]]), "解鎖成就：甲")
        XCTAssertEqual(AchievementToast.message(for: list), "解鎖了 3 個成就")
    }
}
