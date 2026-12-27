import SwiftUI

/// 設定頁天空裡的成就（2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」）：
/// 一顆「拿到 8／13 張 ›」推所有成就頁，下面最多三張拿到的貼紙站在弧線上；一張都沒有就只有那顆字鈕。
/// 放在 `HorizonSkySection` 裡；有貼紙時 gap 要給 0，貼紙才站得到弧線上。
/// 資料由設定頁讀好交進來，這裡只畫。
struct AchievementsEntry: View {
    let board: AchievementBoard
    let onOpen: (AchievementProgress) -> Void
    let onOpenAll: () -> Void

    var body: some View {
        let stickers = board.skyStickers
        VStack(spacing: Token.Space.m) {
            seeAllButton
            if !stickers.isEmpty {
                CrestShelf {
                    ForEach(Array(stickers.enumerated()), id: \.element.id) { index, item in
                        AchievementCard(item: item, isFresh: board.isFresh(item), place: .sky) {
                            onOpen(item)
                        }
                        .rotationEffect(.degrees(Self.tilt(at: index, of: stickers.count)))
                    }
                }
            }
        }
    }

    private var seeAllButton: some View {
        Button(action: onOpenAll) {
            HStack(spacing: Token.Space.xs) {
                Text("拿到 " + Self.score(board))
                Image(systemName: "chevron.right")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .font(Token.Fonts.secondary.weight(.semibold))
            .foregroundStyle(Token.Colors.textPrimary)
            .padding(.horizontal, Token.Space.l)
            .frame(minHeight: Token.Shape.minTap)
            .contentShape(Rectangle())
        }
        // 清單的一列裡有好幾顆鈕時，不寫這個整列都會變成那顆鈕。
        .buttonStyle(.plain)
        .accessibilityHint("點兩下看全部成就")
    }

    /// 左邊往左斜、右邊往右斜，正中間那張是直的。
    static func tilt(at index: Int, of count: Int) -> Double {
        (Double(index) - Double(count - 1) / 2) * Token.Achievements.skyTilt
    }

    /// 「3／13 張」
    static func score(_ board: AchievementBoard) -> String {
        "\(board.unlockedCount)／\(board.items.count) 張"
    }
}

/// 把幾張貼紙排成一排、底下貼著弧線：中間最高，越往兩邊越低。
/// 自己的底就是弧頂，兩側會排到底線下面，那裡是天空替弧線留的空間。
private struct CrestShelf: Layout {
    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout ()
    ) -> CGSize {
        let width = proposal.width ?? Token.Horizon.designWidth
        let tallest = subviews.map { $0.sizeThatFits(slot(width: width)).height }.max() ?? .zero
        return CGSize(width: width, height: tallest + Token.Achievements.skyLift)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout ()
    ) {
        let middle = CGFloat(subviews.count - 1) / 2
        for (index, subview) in subviews.enumerated() {
            let offset = (CGFloat(index) - middle) * bounds.width * Token.Achievements.skyPitch
            let drop = HorizonCurve.drop(at: offset, width: bounds.width)
            subview.place(
                at: CGPoint(
                    x: bounds.midX + offset,
                    y: bounds.maxY - Token.Achievements.skyLift + drop
                ),
                anchor: .bottom,
                proposal: slot(width: bounds.width)
            )
        }
    }

    private func slot(width: CGFloat) -> ProposedViewSize {
        ProposedViewSize(width: width * Token.Achievements.skyPitch, height: nil)
    }
}

extension HorizonCurve {
    /// 離弧頂左右 `offset` 遠的地方，弧線比弧頂低多少。
    static func drop(at offset: CGFloat, width: CGFloat) -> CGFloat {
        let radius = radius(width: width)
        return radius - max(radius * radius - offset * offset, .zero).squareRoot()
    }
}
