import Foundation

/// 字數目標走到哪（2026-12-20）。目標是自己設的：只講到了沒，不算完成率、不打分數。
struct GoalProgress: Equatable {
    let count: Int
    let goal: Int

    /// 0～1，畫細條用；超過目標就是滿的。
    var fraction: Double {
        min(Double(max(count, 0)) / Double(max(goal, 1)), 1)
    }

    var isReached: Bool {
        count >= goal
    }

    /// 從目標以下變成到了目標。本來就到了、掉回以下都不算。
    static func crosses(from old: Int, to new: Int, goal: Int) -> Bool {
        old < goal && new >= goal
    }
}
