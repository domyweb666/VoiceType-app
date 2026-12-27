import SwiftUI

/// 錄音大鈕的長相（使用規則第 14 條），照 domy-design 的 HeroButton 待機狀態：
/// 外環、圓盤、麥克風（顏色見 `Token.Colors.action*`），第 2 級陰影。只管長相；按下縮放與開面板在 `HomeView`。
/// 2026-11-14 米選照 domy：拿掉 11/07 快門式那圈上亮下暗，外環從金色半透明改淡金。
/// 2026-11-27 B 版：從畫面正中央收進底部托盤，整顆縮成 112（尺寸在 `Token.Shape.record*`）。
/// 2026-12-10 米：「改成紅按鈕，顯眼」「模擬成真實麥克風」：圓盤改紅、放大到 128，
/// 中間的系統麥克風圖示換成畫出來的錄音室麥克風。
/// 2026-12-15 米選「2 快門」（畫布 recbtn-r2）：主字色粗外圈套紅圓盤，像相機快門。
/// 麥克風、光暈、陰影都拿掉，只剩一圈一盤。
/// 2026-12-27 米：「用 E 地平線」：外圈改深紫，尺寸不變；錄音中同一個外圈，裡面換成圓角紅方塊（`isRecording`）。
struct RecordButtonLabel: View {
    var isRecording = false

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Token.Horizon.line, lineWidth: Token.Shape.recordRing)
            if isRecording {
                RoundedRectangle(
                    cornerRadius: Token.Horizon.radiusStopGlyph,
                    style: .continuous
                )
                .fill(Token.Colors.actionFill)
                .frame(width: Token.Horizon.stopGlyph, height: Token.Horizon.stopGlyph)
            } else {
                Circle()
                    .fill(Token.Colors.actionFill)
                    .frame(width: Token.Shape.recordDisc, height: Token.Shape.recordDisc)
            }
        }
        .frame(width: Token.Shape.recordTap, height: Token.Shape.recordTap)
        .contentShape(Circle())
    }
}
