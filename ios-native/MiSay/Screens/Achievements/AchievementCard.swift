import SwiftUI

/// 一格貼紙卡（2026-12-15 照豆鍵）：貼紙、名稱、下面一行小字；拿到了還沒點開看過的右上角掛「新」。
/// 設定頁那排用小的（小字是拿到那天或數到多少），所有成就頁用大的（小字是條件）。點了打開單張詳情。
struct AchievementCard: View {
    enum Size {
        case strip
        case grid
    }

    static let newTag = "新"

    let item: AchievementProgress
    let isFresh: Bool
    let size: Size
    let onOpen: () -> Void

    @ScaledMetric(relativeTo: .body) private var stripSticker = Token.Achievements.stripSticker
    @ScaledMetric(relativeTo: .body) private var gridSticker = Token.Achievements.gridSticker
    @ScaledMetric(relativeTo: .body) private var stripWidth = Token.Achievements.stripCardWidth

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Token.Shape.radiusRow)
        Button(action: onOpen) {
            VStack(spacing: Token.Space.xs) {
                StickerView(item: item, size: size == .strip ? stripSticker : gridSticker)
                Text(item.achievement.title)
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(
                        item.isUnlocked ? Token.Achievements.cream : Token.Achievements
                            .creamSecondary
                    )
                Text(Self.caption(item, size: size))
                    .font(size == .strip ? Token.Fonts.footnote : Token.Fonts.secondary)
                    .foregroundStyle(Token.Achievements.creamSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Token.Space.s)
            .padding(.vertical, Token.Space.m)
            .frame(width: size == .strip ? stripWidth : nil)
            .frame(maxWidth: size == .grid ? .infinity : nil, maxHeight: .infinity, alignment: .top)
            .background(Token.Achievements.card, in: shape)
            .overlay(alignment: .topTrailing) {
                if isFresh {
                    newTagView
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(StickerPressStyle())
        .accessibilityLabel(Self.spoken(item))
        .accessibilityValue(isFresh ? Self.newTag : "")
        .accessibilityHint("點兩下拿起來看")
    }

    private var newTagView: some View {
        Text(Self.newTag)
            .font(Token.Fonts.footnote.weight(.bold))
            .foregroundStyle(Token.Achievements.onGold)
            .padding(.horizontal, Token.Space.s)
            .padding(.vertical, Token.Space.xs)
            .background(Token.Achievements.gold, in: Capsule())
            .padding(Token.Space.s)
            .accessibilityHidden(true)
    }

    /// 設定頁那排：「12/13 拿到」「6／10」。所有成就頁：條件，沒拿到的累積型後面接數到多少。
    static func caption(
        _ item: AchievementProgress,
        size: Size,
        calendar: Calendar = Calendar(identifier: .gregorian)
    )
        -> String
    {
        switch size {
        case .strip:
            if let unlockedAt = item.unlockedAt {
                return shortDay(unlockedAt, calendar: calendar) + " 拿到"
            }
            return count(item)
        case .grid:
            guard !item.isUnlocked, item.achievement.goal > 1 else {
                return item.achievement.detail
            }
            return item.achievement.detail + "・" + count(item)
        }
    }

    /// 「6／10」「1,000／1,000」：數到多少，不超過目標。
    static func count(_ item: AchievementProgress) -> String {
        let goal = item.achievement.goal
        return "\(min(max(item.value, 0), goal).formatted())／\(goal.formatted())"
    }

    /// 「2026/12/13」：詳情頁的日期膠囊。用西元，不跟著系統換成民國或其他曆法。
    static func day(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d/%02d/%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// 「12/13」：設定頁那排的小卡。
    static func shortDay(
        _ date: Date,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        let parts = calendar.dateComponents([.month, .day], from: date)
        return String(format: "%02d/%02d", parts.month ?? 0, parts.day ?? 0)
    }

    /// 讀屏：「第一聲，已拿到，2026/12/13」「說上手了，還沒拿到，錄滿 10 段，進度百分之 60」。
    static func spoken(
        _ item: AchievementProgress,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        let name = item.achievement.title
        if let unlockedAt = item.unlockedAt {
            return "\(name)，已拿到，\(day(unlockedAt, calendar: calendar))"
        }
        var text = "\(name)，還沒拿到，\(item.achievement.detail)"
        if let percent = AchievementBoard.ringPercent(item) {
            text += "，進度百分之 \(percent)"
        }
        return text
    }
}

/// 貼紙卡按下去縮一點；減少動態時不縮，改變淡。
private struct StickerPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(
                configuration.isPressed && !reduceMotion ? Token.Motion.recordPressScale : 1
            )
            .opacity(configuration.isPressed && reduceMotion ? Token.Motion.pressedOpacity : 1)
            .animation(Token.Motion.recordPress(reduceMotion), value: configuration.isPressed)
    }
}
