import SwiftUI

/// 錄音畫面 B 版「上面看、下面按」的骨架（2026-11-27 米選定）：
/// 上半部給人看（計時、聲波、狀態），能按的全收在底部，拇指按得到。
/// 首頁待機、錄音中、被打斷、整理中、完成、各種失敗都套這一個，鈕才會一直在同一個位置。
/// 上半部太高（字放大、小手機、半頁面板）時自己捲，底下那塊固定不動；放在原生分頁列上方，靠安全區讓開。
/// 2026-12-15 米：「我其實不喜歡…那個長方形的白框」：底下那塊的白底與陰影拿掉，鈕直接放在紙白底上。
/// 上下內距留著，鈕的高度跟以前一樣，拇指不用重新找；左右內距拿掉，整寬的鈕跟上面的白卡、狀態條一樣寬，
/// 沒有白框框住以後才不會比上面窄一截。
/// 2026-12-27 米：「用 E 地平線」：上半部拆成 `sky`（標題）和 `ground`（內容）。首頁上圓升高成平緩的弧，
/// 標題在弧線上面置中，內容在淡紫裡自己捲，鈕照樣固定在底部。文字稿頁的半頁面板兩塊疊在一起，長相不變。
struct RecordingTrayLayout<Sky: View, Ground: View, Tray: View>: View {
    /// 首頁上弧頂多一顆勾。
    var isDone = false
    @ViewBuilder let sky: Sky
    @ViewBuilder let ground: Ground
    @ViewBuilder let tray: Tray

    @Environment(\.horizon) private var horizon
    /// 標題實際多高，圓照它讓位。
    @State private var skyHeight: CGFloat = .zero

    var body: some View {
        if let horizon {
            raisedBody(horizon)
        } else {
            sheetBody
        }
    }

    private var sheetBody: some View {
        VStack(spacing: Token.Space.m) {
            ScrollView {
                VStack(alignment: .leading, spacing: Token.Space.l) {
                    sky
                    ground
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

    private func raisedBody(_ horizon: HorizonContext) -> some View {
        let scene = HorizonScene.raised(skyHeight: skyHeight, isDone: isDone)
        let shownHeight = horizon.metrics.skyHeight(in: scene)
        return VStack(spacing: .zero) {
            ScrollView {
                VStack(spacing: Token.Space.m) {
                    sky
                }
                .padding(.top, Token.Space.m)
                .multilineTextAlignment(.center)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    skyHeight = height
                }
                .frame(maxWidth: .infinity, minHeight: shownHeight)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: shownHeight)
            ScrollView {
                VStack(alignment: .leading, spacing: Token.Space.l) {
                    ground
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, Token.Space.xl)
            }
            .scrollBounceBehavior(.basedOnSize)
            .padding(.top, horizon.metrics.gapBelowSky(in: scene))
            VStack(spacing: Token.Space.s) {
                tray
            }
            .frame(maxWidth: .infinity)
            .padding(.top, Token.Space.m)
        }
        .padding(.horizontal, Token.Space.screen)
        .padding(.bottom, Token.Space.l)
        .reportsScene(scene, to: horizon)
    }
}
