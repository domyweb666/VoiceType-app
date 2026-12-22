import SwiftUI

/// 錄音畫面 B 版「上面看、下面按」的骨架（2026-11-27 米選定）：
/// 上半部給人看（計時、聲波、狀態），能按的全收在底部，拇指按得到。
/// 首頁待機、錄音中、被打斷、整理中、完成、各種失敗都套這一個，鈕才會一直在同一個位置。
/// 上半部太高（字放大、小手機、半頁面板）時自己捲，底下那塊固定不動；放在原生分頁列上方，靠安全區讓開。
/// 2026-12-15 米：「我其實不喜歡…那個長方形的白框」：底下那塊的白底與陰影拿掉，鈕直接放在紙白底上。
/// 上下內距留著，鈕的高度跟以前一樣，拇指不用重新找；左右內距拿掉，整寬的鈕跟上面的白卡、狀態條一樣寬，
/// 沒有白框框住以後才不會比上面窄一截。
struct RecordingTrayLayout<Stage: View, Tray: View>: View {
    @ViewBuilder let stage: Stage
    @ViewBuilder let tray: Tray

    var body: some View {
        VStack(spacing: Token.Space.m) {
            ScrollView {
                VStack(alignment: .leading, spacing: Token.Space.l) {
                    stage
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Token.Space.m)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: Token.Space.s) {
                tray
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Token.Space.l)
        }
        .padding(.horizontal, Token.Space.screen)
        .padding(.bottom, Token.Space.l)
    }
}
