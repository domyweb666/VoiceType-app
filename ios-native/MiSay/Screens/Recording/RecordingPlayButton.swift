import SwiftUI

/// 重播鈕：圓底一個播放或暫停。詢問頁那顆深底白圖，清單裡的灰底深圖。
struct RecordingPlayButton: View {
    let isPlaying: Bool
    /// 讀屏唸的是哪一段，例如「今天 09:12 那段」。
    let subject: String
    var isProminent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(Token.Fonts.rowTitle)
                .foregroundStyle(isProminent ? Token.Colors.onAccent : Token.Colors.textPrimary)
                .frame(width: size, height: size)
                .background(
                    isProminent ? Token.Colors.textPrimary : Token.Colors.sunkenBackground,
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((isPlaying ? "暫停" : "播放") + subject)
    }

    private var size: CGFloat {
        isProminent ? Token.Shape.primaryTap : Token.Shape.minTap
    }
}
