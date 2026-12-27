import SwiftUI

/// 一張成就貼紙：拿到的是原圖，沒拿到的是同一張圖變淡（2026-12-27 地平線的設計稿）。
/// 只定高度，寬照圖自己的比例，換成直式的圖也放得進來。圖不給語音朗讀，名稱和狀態由外面那一層唸。
struct StickerView: View {
    let item: AchievementProgress
    let height: CGFloat

    var body: some View {
        Image(item.achievement.imageName)
            .resizable()
            .scaledToFit()
            .shadow(
                color: Token.Achievements.stickerShadow,
                radius: height * Token.Achievements.shadowRadius,
                y: height * Token.Achievements.shadowY
            )
            .opacity(item.isUnlocked ? 1 : Token.Achievements.lockedOpacity)
            .frame(height: height)
            .accessibilityHidden(true)
    }
}
