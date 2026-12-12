import Foundation

/// 成就（2026-12-10 米：「加入成就」）。這個資料夾只用 Foundation，不碰米說的畫面和資料，
/// 蔬菜家族其他 App 要用時整個資料夾搬過去（或之後搬進 VeggieKit），只換自己那份清單和算數字的地方。
///
/// 一個成就就是「某個數字到了多少」：數字叫 metric（例如 "recordings"），每個 App 自己算好交進來。
/// 引擎不知道數字怎麼來，只負責比、記下第一次達到的日子、回報這次新解鎖的。
struct Achievement: Identifiable, Hashable, Sendable {
    /// 存在 UserDefaults 裡的身分，改了等於那個成就重來。
    let id: String
    let title: String
    let detail: String
    let systemImage: String
    let metric: String
    let goal: Int
}

/// 一個成就現在走到哪。解鎖過就算解鎖，數字後來變少（刪了文字稿）也不收回。
struct AchievementProgress: Identifiable, Equatable, Sendable {
    let achievement: Achievement
    let value: Int
    let unlockedAt: Date?

    var id: String {
        achievement.id
    }

    var isUnlocked: Bool {
        unlockedAt != nil
    }

    /// 0～1，畫進度條用；解鎖過就是滿的。
    var fraction: Double {
        guard !isUnlocked else {
            return 1
        }
        return min(Double(max(value, 0)) / Double(max(achievement.goal, 1)), 1)
    }
}

/// 記哪些成就在哪天解鎖。存一個字典（成就 id → 1970 起的秒數）在 UserDefaults。
struct AchievementLedger {
    static let defaultKey = "achievements.unlocked"

    let defaults: UserDefaults
    let key: String

    init(defaults: UserDefaults = .standard, key: String = Self.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    /// 從沒記過（新裝、剛清資料）。第一次記的時候一口氣解鎖很多個，畫面上只講一句總數。
    var hasStarted: Bool {
        defaults.object(forKey: key) != nil
    }

    func unlockedDates() -> [String: Date] {
        let stored = defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
        return stored.mapValues { Date(timeIntervalSince1970: $0) }
    }

    /// 照現在的數字更新：到了目標還沒記的，記成 `now`。回傳這次新解鎖的，照清單的順序。
    /// 沒有新解鎖也會寫一次空字典，之後 `hasStarted` 就是真的。
    @discardableResult
    func record(
        _ metrics: [String: Int],
        in list: [Achievement],
        now: Date = .now
    ) -> [Achievement] {
        var stored = defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
        let fresh = list.filter { achievement in
            stored[achievement.id] == nil && (metrics[achievement.metric] ?? 0) >= achievement.goal
        }
        for achievement in fresh {
            stored[achievement.id] = now.timeIntervalSince1970
        }
        if !fresh.isEmpty || !hasStarted {
            defaults.set(stored, forKey: key)
        }
        return fresh
    }

    /// 清單上每一個走到哪，照清單的順序。不寫入；要記下來先叫 `record`。
    func progress(_ metrics: [String: Int], in list: [Achievement]) -> [AchievementProgress] {
        let dates = unlockedDates()
        return list.map { achievement in
            AchievementProgress(
                achievement: achievement,
                value: metrics[achievement.metric] ?? 0,
                unlockedAt: dates[achievement.id]
            )
        }
    }

    func reset() {
        defaults.removeObject(forKey: key)
    }
}

/// 連續幾天：一天算一格，那天有東西就算。回傳最長的一段（以前連過的也算數，成就不收回）。
enum AchievementStreak {
    static func longestRun(of dates: [Date], calendar: Calendar = .current) -> Int {
        let days = Set(dates.map { calendar.startOfDay(for: $0) }).sorted()
        var longest = 0
        var current = 0
        var previous: Date?
        for day in days {
            if let previous, calendar.dateComponents([.day], from: previous, to: day).day == 1 {
                current += 1
            } else {
                current = 1
            }
            longest = max(longest, current)
            previous = day
        }
        return longest
    }
}
