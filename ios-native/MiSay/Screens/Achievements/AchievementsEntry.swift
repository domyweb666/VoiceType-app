import SwiftUI

/// 設定頁最上面的成就卡（2026-12-15 米：「成就參考豆鍵，要有貼紙然後放在最上方」）：
/// 深紫卡，標題和拿到幾張，一排橫滑的小貼紙卡（新拿到的、最近拿到的、快拿到的），最下面一列「所有成就 ›」。
/// 資料由設定頁讀好交進來，這裡只畫。
struct AchievementsEntry: View {
    let board: AchievementBoard
    let onOpen: (AchievementProgress) -> Void
    let onOpenAll: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Token.Shape.radiusSheet)
        VStack(alignment: .leading, spacing: .zero) {
            header
            let strip = board.strip
            if !strip.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: Token.Space.s) {
                        ForEach(strip) { item in
                            AchievementCard(
                                item: item,
                                isFresh: board.isFresh(item),
                                size: .strip
                            ) {
                                onOpen(item)
                            }
                        }
                    }
                    .padding(Token.Space.m)
                }
            }
            Rectangle()
                .fill(Token.Achievements.separator)
                .frame(height: Token.Shape.hairline)
            seeAllRow
        }
        .background(Token.Achievements.background, in: shape)
        .clipShape(shape)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
            Text("成就")
                .font(Token.Fonts.sectionTitle)
                .foregroundStyle(Token.Achievements.cream)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Token.Space.s)
            Text(Self.score(board))
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Achievements.creamSecondary)
        }
        .padding(.horizontal, Token.Space.l)
        .padding(.top, Token.Space.l)
        .padding(.bottom, Token.Space.xs)
    }

    private var seeAllRow: some View {
        Button(action: onOpenAll) {
            HStack(spacing: Token.Space.m) {
                Image(systemName: "seal")
                    .foregroundStyle(Token.Achievements.gold)
                    .accessibilityHidden(true)
                Text("所有成就")
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Achievements.cream)
                Spacer(minLength: Token.Space.s)
                Image(systemName: "chevron.right")
                    .font(Token.Fonts.footnote.weight(.semibold))
                    .foregroundStyle(Token.Achievements.creamTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Token.Space.l)
            .frame(minHeight: Token.Shape.primaryTap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 「3／13 張」
    static func score(_ board: AchievementBoard) -> String {
        "\(board.unlockedCount)／\(board.items.count) 張"
    }
}
