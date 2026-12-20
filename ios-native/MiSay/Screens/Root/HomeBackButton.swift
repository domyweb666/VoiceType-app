import SwiftUI

/// 文字稿、設定左上角回錄音頁的鈕。兩頁都是自己一疊，最外層沒有系統的返回鈕。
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
