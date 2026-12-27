import SwiftUI

/// 一張可以點的貼紙，點了打開單張詳情；拿到了還沒點開看過的右上角掛一顆小的「新」。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：不要小卡，直接放在底色上。
/// 設定頁天空裡只有貼紙；所有成就頁下面多名稱和一行小字（拿到那天，或數到多少）。條件在單張詳情看。
struct AchievementCard: View {
    enum Place {
        case sky
        case grid
    }

    static let newTag = "新"

    let item: AchievementProgress
    let isFresh: Bool
    let place: Place
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: Token.Space.xs) {
                StickerView(item: item, height: stickerHeight)
                    .overlay(alignment: .topTrailing) {
                        if isFresh {
                            newTagView
                        }
                    }
                if place == .grid {
                    texts
                }
            }
            .frame(maxWidth: place == .grid ? .infinity : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(StickerPressStyle())
        .accessibilityLabel(Self.spoken(item))
        .accessibilityValue(isFresh ? Self.newTag : "")
        .accessibilityHint("點兩下拿起來看")
    }

    private var stickerHeight: CGFloat {
        place == .sky ? Token.Achievements.skySticker : Token.Achievements.gridSticker
    }

    @ViewBuilder
    private var texts: some View {
        Text(item.achievement.title)
            .font(Token.Fonts.secondary.weight(.semibold))
            .foregroundStyle(
                item.isUnlocked ? Token.Colors.textPrimary : Token.Horizon.groundSecondary
            )
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        Text(Self.caption(item))
            .font(Token.Fonts.footnote)
            .foregroundStyle(Token.Horizon.groundSecondary)
            // 「48,600／100,000」比一格寬，縮一點，不從數字中間斷行。
            .lineLimit(1)
            .minimumScaleFactor(Token.Horizon.labelMinScale)
    }

    private var newTagView: some View {
        Text(Self.newTag)
            .font(Token.Achievements.newTag)
            .foregroundStyle(Token.Colors.onAccent)
            .padding(.horizontal, Token.Space.s)
            .background(Token.Horizon.line, in: Capsule())
            // 字放到最大時會蓋掉半張貼紙，讀屏另外會唸「新」，這裡放大到一半就停。
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
    }

    /// 「12/13」「6／10」：拿到的寫那天，沒拿到的寫數到多少。
    static func caption(
        _ item: AchievementProgress,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        if let unlockedAt = item.unlockedAt {
            return shortDay(unlockedAt, calendar: calendar)
        }
        return count(item)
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

    /// 「12/13」：所有成就頁貼紙下面那行。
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

/// 貼紙按下去縮一點；減少動態時不縮，改變淡。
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
