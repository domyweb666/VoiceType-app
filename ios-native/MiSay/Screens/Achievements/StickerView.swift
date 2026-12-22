import SwiftUI

/// 一張芋頭貼紙（2026-12-15 照豆鍵）：拿到的是原圖；沒拿到的是同一張圖壓成半透明白剪影
/// （白邊的輪廓還在），目標大於 1 的再疊一圈進度環。圖不給語音朗讀，名稱和狀態由外面那一層唸。
struct StickerView: View {
    let item: AchievementProgress
    let size: CGFloat

    var body: some View {
        ZStack {
            if item.isUnlocked {
                Image(item.achievement.imageName)
                    .resizable()
                    .scaledToFit()
                    .shadow(
                        color: Token.Achievements.stickerShadow,
                        radius: size * Token.Achievements.shadowRadius,
                        y: size * Token.Achievements.shadowY
                    )
            } else {
                Image(item.achievement.imageName)
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .foregroundStyle(Token.Achievements.silhouette)
                if let percent = AchievementBoard.ringPercent(item) {
                    ProgressRing(percent: percent, stickerSize: size)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 剪影中間的一圈進度和百分比。
private struct ProgressRing: View {
    /// 從 12 點鐘方向開始畫
    private static let start = Angle.degrees(-90)

    let percent: Int
    let stickerSize: CGFloat

    var body: some View {
        let lineWidth = stickerSize * Token.Achievements.ringLine
        let side = stickerSize * Token.Achievements.ringSize
        ZStack {
            Circle()
                .stroke(Token.Achievements.ringTrack, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(percent) / 100)
                .stroke(
                    Token.Achievements.gold,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(Self.start)
            Text(verbatim: "\(percent)%")
                .font(Token.Achievements.ringText(stickerSize))
                .foregroundStyle(Token.Achievements.cream)
        }
        .frame(width: side, height: side)
    }
}
