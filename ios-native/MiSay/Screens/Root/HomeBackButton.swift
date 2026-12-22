import SwiftUI

/// 設定左上角回錄音頁的鈕。那頁是自己一疊，最外層沒有系統的返回鈕。
/// 文字稿頁 2026-12-22 拿掉了，只留給滑不了的人（`AssistiveHomeBackButton`）。
struct HomeBackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Token.Space.xs) {
                Image(systemName: "chevron.left")
                Text("錄音")
            }
        }
        .accessibilityLabel("回錄音")
        .tint(Token.Colors.link)
    }
}

/// 文字稿頁用：平常不出現（往左滑就回錄音頁），開著旁白或切換控制時才出現，不然那頁出不去。
struct AssistiveHomeBackButton: View {
    let action: () -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitchControlOn

    var body: some View {
        if isVoiceOverOn || isSwitchControlOn {
            HomeBackButton(action: action)
        }
    }
}
