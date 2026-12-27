import SwiftUI

/// 重播鈕：圓底一個播放或暫停。詢問頁那顆深底白圖，清單裡的灰底深圖。
struct RecordingPlayButton: View {
    let isPlaying: Bool
    /// 讀屏唸的是哪一段，例如「今天 09:12 那段」。
    let subject: String
    var isProminent = false
    let action: () -> Void

    @Environment(\.horizon) private var horizon

    var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(Token.Fonts.rowTitle)
                .foregroundStyle(isProminent ? prominentInk : Token.Colors.textPrimary)
                .frame(width: size, height: size)
                .background(
                    isProminent ? prominentFill : Token.Colors.sunkenBackground,
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((isPlaying ? "暫停" : "播放") + subject)
    }

    /// 首頁地平線上跟圓的粗邊同一個深紫（2026-12-27）。
    private var prominentFill: Color {
        horizon == nil ? Token.Colors.textPrimary : Token.Horizon.line
    }

    private var prominentInk: Color {
        horizon == nil ? Token.Colors.onAccent : Token.Horizon.ground
    }

    private var size: CGFloat {
        isProminent ? Token.Shape.primaryTap : Token.Shape.minTap
    }
}
