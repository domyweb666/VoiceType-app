import SwiftUI

/// 原地版與半頁版的外框（2026-11-26 米：首頁錄音時留在這頁，不要彈出視窗；編輯頁「接著錄」照舊是半頁）。
/// 2026-11-27 B 版之後兩邊的內容是同一套（上半部＋底部托盤），這裡只管外框不一樣的地方：
/// 半頁面板不准下滑關掉（03-線框「錄到一半誤滑就丟掉」）。
/// 2026-12-27 米：「用 E 地平線」：首頁的底是地平線那個圓，畫在 `HomeView`，這裡不蓋底色；換階段時內容淡入淡出，圓自己升降。
extension RecordingSheetView {
    var inlineBody: some View {
        ZStack {
            phaseContent
        }
        .animation(Token.Horizon.swap(reduceMotion), value: phase)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 底色跟首頁一樣用紙白（原本面板是白底）。2026-12-15 底下的白色托盤拿掉後照舊：
    /// 被打斷那張白卡、整理中的進度卡、完成的預覽卡、狀態條都是白的，要襯在紙白上才看得出來。
    var sheetBody: some View {
        phaseContent
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, Token.Space.s)
            .background(Token.Colors.groupedBackground)
            .interactiveDismissDisabled()
    }
}
