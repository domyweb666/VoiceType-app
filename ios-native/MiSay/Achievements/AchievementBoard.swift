import Foundation

/// 成就畫面要排的樣子（2026-12-15 貼紙改版，照豆鍵）：從進度和看過的集合算，不讀不寫。
/// 設定頁那張卡、所有成就頁、單張詳情都看這一份。
struct AchievementBoard: Equatable {
    /// 設定頁那一排：最近拿到的放幾張、快拿到的放幾張（照豆鍵）。
    static let recentLimit = 3
    static let nearLimit = 3

    let items: [AchievementProgress]
    let seen: Set<String>

    var unlockedCount: Int {
        items.filter(\.isUnlocked).count
    }

    /// 設定頁橫滑那排：新拿到的、最近拿到的、快拿到的（沒拿到但數字走了一點的，走最多的在前）。
    var strip: [AchievementProgress] {
        let fresh = items.filter(isFresh)
        let recent = items
            .filter { $0.isUnlocked && !isFresh($0) }
            .sorted { ($0.unlockedAt ?? .distantPast) > ($1.unlockedAt ?? .distantPast) }
            .prefix(Self.recentLimit)
        let near = items
            .filter { (Self.ringPercent($0) ?? 0) > 0 }
            .sorted { (Self.ringPercent($0) ?? 0) > (Self.ringPercent($1) ?? 0) }
            .prefix(Self.nearLimit)
        return fresh + recent + near
    }

    /// 拿到了、還沒點開看過：卡片右上角掛「新」。
    func isFresh(_ item: AchievementProgress) -> Bool {
        item.isUnlocked && !seen.contains(item.id)
    }

    /// 同一個數字的那一區，照清單的順序。
    func items(metric: String) -> [AchievementProgress] {
        items.filter { $0.achievement.metric == metric }
    }

    /// 進度環的百分比：沒拿到、而且不是做一次就算的（目標大於 1）才有。無條件捨去，沒到不會寫 100%。
    static func ringPercent(_ item: AchievementProgress) -> Int? {
        guard !item.isUnlocked, item.achievement.goal > 1 else {
            return nil
        }
        return Int(item.fraction * 100)
    }
}
