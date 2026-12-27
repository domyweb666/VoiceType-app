import SwiftUI

/// 膠囊（設定列的 picker、錄音畫面的「錄音中」）：淡紫底、深紫字、34 高。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：原本是粉紅底。放在淡紫上時要自己給白底。
/// 只管長相；能不能按由外面包的 `Menu` 或 `Button` 決定。
/// `isMuted`：錄音被打斷時的「沒在收音」（B 版 2026-11-27），換成灰底灰字，一眼跟「正在聽」分得開。
struct AccentCapsule<Content: View>: View {
    var isMuted = false
    /// 首頁地平線照設計稿用白的、灰的底配主字色（2026-12-27）。
    var fill = Token.Horizon.ground
    var ink = Token.Horizon.line
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: Token.Space.s) {
            content
        }
        .font(Token.Fonts.callout)
        .foregroundStyle(isMuted ? Token.Colors.textSecondary : ink)
        .padding(.horizontal, Token.Space.m)
        .frame(minHeight: Token.Shape.pickerHeight)
        .background(
            isMuted ? Token.Colors.sunkenBackground : fill,
            in: Capsule()
        )
    }
}
