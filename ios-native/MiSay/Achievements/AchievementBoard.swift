import Foundation

/// 成就畫面要排的樣子（2026-12-15 貼紙改版，照豆鍵）：從進度和看過的集合算，不讀不寫。
/// 設定頁的天空、所有成就頁、單張詳情都看這一份。
struct AchievementBoard: Equatable {
    /// 設定頁天空裡最多站幾張貼紙。
    static let skyLimit = 3

    let items: [AchievementProgress]
    let seen: Set<String>

    var unlockedCount: Int {
        items.filter(\.isUnlocked).count
    }

    /// 拿到幾成（0～1），所有成就頁那條弧線照它走。還沒讀到清單時是 0。
    var fraction: Double {
        items.isEmpty ? 0 : Double(unlockedCount) / Double(items.count)
    }

    /// 設定頁天空裡那幾張：只放拿到的，還沒看過的在前（不然「新」會被擠掉），各自最近拿到的在前。
    var skyStickers: [AchievementProgress] {
        let unlocked = items
            .filter(\.isUnlocked)
            .sorted { ($0.unlockedAt ?? .distantPast) > ($1.unlockedAt ?? .distantPast) }
        let seenOnes = unlocked.filter { !isFresh($0) }
        return Array((unlocked.filter(isFresh) + seenOnes).prefix(Self.skyLimit))
    }

    /// 拿到了、還沒點開看過：卡片右上角掛「新」。
    func isFresh(_ item: AchievementProgress) -> Bool {
        item.isUnlocked && !seen.contains(item.id)
    }

    /// 同一個數字的那一區，照清單的順序。
    func items(metric: String) -> [AchievementProgress] {
        items.filter { $0.achievement.metric == metric }
    }

    /// 讀屏唸的進度百分比：沒拿到、而且不是做一次就算的（目標大於 1）才有。無條件捨去，沒到不會寫 100%。
    static func ringPercent(_ item: AchievementProgress) -> Int? {
        guard !item.isUnlocked, item.achievement.goal > 1 else {
            return nil
        }
        return Int(item.fraction * 100)
    }
}
