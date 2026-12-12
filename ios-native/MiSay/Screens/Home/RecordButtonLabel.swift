import SwiftUI

/// 錄音大鈕的長相（使用規則第 14 條），照 domy-design 的 HeroButton 待機狀態：
/// 外環、圓盤、麥克風（顏色見 `Token.Colors.action*`），第 2 級陰影。只管長相；按下縮放與開面板在 `HomeView`。
/// 2026-11-14 米選照 domy：拿掉 11/07 快門式那圈上亮下暗，外環從金色半透明改淡金。
/// 2026-11-27 B 版：從畫面正中央收進底部托盤，整顆縮成 112（尺寸在 `Token.Shape.record*`）。
/// 2026-12-10 米：「改成紅按鈕，顯眼」「模擬成真實麥克風」：圓盤改紅、放大到 128，
/// 中間的系統麥克風圖示換成畫出來的錄音室麥克風（`MicrophoneGlyph`）。
struct RecordButtonLabel: View {
    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Token.Colors.actionRing, lineWidth: Token.Shape.recordRing)
            Circle()
                .fill(Token.Colors.actionFill)
                .frame(width: Token.Shape.recordDisc, height: Token.Shape.recordDisc)
                .shadow(
                    color: Token.Colors.shadow.opacity(Token.Elevation.recordShadowOpacity),
                    radius: Token.Elevation.recordShadowRadius,
                    y: Token.Elevation.recordShadowY
                )
            MicrophoneGlyph()
        }
        .frame(width: Token.Shape.recordTap, height: Token.Shape.recordTap)
    }
}
