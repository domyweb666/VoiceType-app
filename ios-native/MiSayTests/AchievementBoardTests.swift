@testable import MiSay
import UIKit
import XCTest

/// 2026-12-15 貼紙改版：看過的集合、「新」、設定頁那排怎麼排、四區、卡片小字、貼紙圖。
/// 每個測試用自己的 UserDefaults，不碰 App 的那份。
final class AchievementBoardTests: XCTestCase {
    private let suite = "AchievementBoardTests"
    /// 套件名不是 App 自己的 id，不會是 nil；真的拿不到才退回 standard（只在測試裡）。
    private var defaults: UserDefaults {
        UserDefaults(suiteName: suite) ?? .standard
    }

    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        super.setUp()
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func achievement(_ id: String, metric: String = "n", goal: Int) -> Achievement {
        Achievement(
            id: id,
            title: id,
            detail: "條件\(id)",
            systemImage: "star",
            metric: metric,
            goal: goal
        )
    }

    private func progress(
        _ id: String,
        value: Int,
        goal: Int,
        unlockedDaysAgo: Int? = nil
    ) -> AchievementProgress {
        AchievementProgress(
            achievement: achievement(id, goal: goal),
            value: value,
            unlockedAt: unlockedDaysAgo.map { day.addingTimeInterval(-Double($0) * 86400) }
        )
    }

    func test看過的集合_記下來會留著_清掉跟解鎖紀錄一起清() {
        let ledger = AchievementLedger(defaults: defaults)
        XCTAssertEqual(ledger.seenIDs(), [])

        ledger.markSeen("a")
        ledger.markSeen("a")
        ledger.markSeen("b")
        XCTAssertEqual(AchievementLedger(defaults: defaults).seenIDs(), ["a", "b"])

        ledger.record(["n": 1], in: [achievement("a", goal: 1)])
        ledger.reset()
        XCTAssertEqual(ledger.seenIDs(), [])
        XCTAssertFalse(ledger.hasStarted)
    }

    func test拿到了沒看過才算新_沒拿到的不算() {
        let got = progress("a", value: 1, goal: 1, unlockedDaysAgo: 0)
        let seenGot = progress("b", value: 1, goal: 1, unlockedDaysAgo: 0)
        let locked = progress("c", value: 0, goal: 1)
        let board = AchievementBoard(items: [got, seenGot, locked], seen: ["b", "c"])

        XCTAssertTrue(board.isFresh(got))
        XCTAssertFalse(board.isFresh(seenGot))
        XCTAssertFalse(board.isFresh(locked))
        XCTAssertEqual(board.unlockedCount, 2)
    }

    func test設定頁那排_新的在前_再來最近拿到的三張_最後快拿到的三張() {
        let items = [
            progress("old", value: 1, goal: 1, unlockedDaysAgo: 9),
            progress("fresh", value: 1, goal: 1, unlockedDaysAgo: 8),
            progress("recent1", value: 1, goal: 1, unlockedDaysAgo: 1),
            progress("recent2", value: 1, goal: 1, unlockedDaysAgo: 2),
            progress("recent3", value: 1, goal: 1, unlockedDaysAgo: 3),
            progress("zero", value: 0, goal: 10),
            progress("near20", value: 2, goal: 10),
            progress("near90", value: 9, goal: 10),
            progress("near50", value: 5, goal: 10),
            progress("near10", value: 1, goal: 10),
            progress("once", value: 0, goal: 1),
        ]
        let seen: Set = ["old", "recent1", "recent2", "recent3"]
        let board = AchievementBoard(items: items, seen: seen)

        XCTAssertEqual(
            board.strip.map(\.id),
            ["fresh", "recent1", "recent2", "recent3", "near90", "near50", "near20"],
            "最舊那張擠出去；沒走動的、做一次就算的不放"
        )
        XCTAssertEqual(AchievementBoard(items: [], seen: []).strip, [])
    }

    func test設定頁天空挑三張拿到的_沒看過的在前_各自最近拿到的在前() {
        let items = [
            progress("seenNew", value: 1, goal: 1, unlockedDaysAgo: 0),
            progress("freshOld", value: 1, goal: 1, unlockedDaysAgo: 8),
            progress("freshNew", value: 1, goal: 1, unlockedDaysAgo: 5),
            progress("seenOld", value: 1, goal: 1, unlockedDaysAgo: 9),
            progress("near", value: 9, goal: 10),
        ]
        let seen: Set = ["seenNew", "seenOld"]

        XCTAssertEqual(
            AchievementBoard(items: items, seen: seen).skyStickers.map(\.id),
            ["freshNew", "freshOld", "seenNew"]
        )
        XCTAssertEqual(
            AchievementBoard(items: items, seen: Set(items.map(\.id))).skyStickers.map(\.id),
            ["seenNew", "freshNew", "freshOld"]
        )
    }

    func test設定頁天空_不到三張有幾張放幾張_沒拿到的不放() {
        let got = progress("got", value: 1, goal: 1, unlockedDaysAgo: 0)
        let near = progress("near", value: 9, goal: 10)

        XCTAssertEqual(
            AchievementBoard(items: [near, got], seen: []).skyStickers.map(\.id),
            ["got"]
        )
        XCTAssertEqual(AchievementBoard(items: [near], seen: []).skyStickers, [])
    }

    func test弧線進度是拿到幾成_沒清單時是零() {
        let got = progress("got", value: 1, goal: 1, unlockedDaysAgo: 0)
        let near = progress("near", value: 9, goal: 10)

        XCTAssertEqual(AchievementBoard(items: [got, near], seen: []).fraction, 0.5)
        XCTAssertEqual(AchievementBoard(items: [], seen: []).fraction, 0)
    }

    func test貼紙站在弧線上_中間最高_到螢幕邊跟弧線一樣低() {
        let width: CGFloat = 402
        XCTAssertEqual(HorizonCurve.drop(at: 0, width: width), 0, accuracy: 0.01)
        XCTAssertGreaterThan(HorizonCurve.drop(at: 100, width: width), 0)
        XCTAssertEqual(
            HorizonCurve.drop(at: -width / 2, width: width),
            HorizonCurve.sag(width: width),
            accuracy: 0.01
        )
    }

    func test進度百分比_沒拿到而且目標大於一才有_無條件捨去() {
        XCTAssertEqual(AchievementBoard.ringPercent(progress("a", value: 6, goal: 10)), 60)
        XCTAssertEqual(AchievementBoard.ringPercent(progress("b", value: 999, goal: 1000)), 99)
        XCTAssertEqual(AchievementBoard.ringPercent(progress("c", value: 0, goal: 3)), 0)
        XCTAssertNil(AchievementBoard.ringPercent(progress("d", value: 0, goal: 1)))
        XCTAssertNil(AchievementBoard.ringPercent(progress(
            "e",
            value: 10,
            goal: 10,
            unlockedDaysAgo: 0
        )))
    }

    func test四區照數字分_每個成就剛好在一區_順序跟清單一樣() {
        let board = AchievementBoard(
            items: AchievementLedger(defaults: defaults).progress([:], in: MiSayAchievements.all),
            seen: []
        )
        let grouped = MiSayAchievements.sections.flatMap { board.items(metric: $0.metric) }

        XCTAssertEqual(MiSayAchievements.sections.map(\.title), ["錄了幾段", "講了多久", "講了多少字", "錄音的日子"])
        XCTAssertEqual(grouped.map(\.id), MiSayAchievements.all.map(\.id))
        XCTAssertEqual(board.items(metric: MiSayAchievements.Metric.recordings).count, 4)
    }

    func test貼紙下面的小字_拿到的寫那天_沒拿到的寫數到多少() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let unlocked = try XCTUnwrap(calendar.date(from: DateComponents(
            year: 2026,
            month: 12,
            day: 5,
            hour: 9
        )))
        let got = AchievementProgress(
            achievement: achievement("a", goal: 1),
            value: 1,
            unlockedAt: unlocked
        )
        let near = progress("b", value: 6, goal: 10)
        let once = progress("c", value: 0, goal: 1)

        XCTAssertEqual(AchievementCard.caption(got, calendar: calendar), "12/05")
        XCTAssertEqual(AchievementCard.caption(near, calendar: calendar), "6／10")
        XCTAssertEqual(AchievementCard.caption(once, calendar: calendar), "0／1")
        XCTAssertEqual(AchievementCard.day(unlocked, calendar: calendar), "2026/12/05")
        XCTAssertEqual(AchievementCard.count(progress("d", value: 12, goal: 10)), "10／10")
        XCTAssertEqual(AchievementCard.spoken(near), "b，還沒拿到，條件b，進度百分之 60")
    }

    func test設定頁那顆字鈕寫拿到幾張() {
        let board = AchievementBoard(
            items: [
                progress("a", value: 1, goal: 1, unlockedDaysAgo: 0),
                progress("b", value: 0, goal: 1),
            ],
            seen: []
        )
        XCTAssertEqual(AchievementsEntry.score(board), "1／2 張")
    }

    func test大貼紙拖著轉有上限() {
        XCTAssertEqual(StickerTilt(x: 90, y: -90), StickerTilt(x: 34, y: -34))
        XCTAssertEqual(StickerTilt.clamp(10), 10)
    }

    /// 貼紙圖名照成就 id；13 張都要真的在 App 的 Assets 裡，少一張畫面就是空的。
    func test十三張貼紙都在App裡() {
        for achievement in MiSayAchievements.all {
            XCTAssertEqual(achievement.imageName, "Stickers/" + achievement.id)
            XCTAssertNotNil(UIImage(named: achievement.imageName), achievement.id)
        }
    }
}
