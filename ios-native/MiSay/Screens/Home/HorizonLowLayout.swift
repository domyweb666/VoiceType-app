import SwiftUI

/// 圓在低處的三個畫面共用的排法：待機、錄音中、整理中（2026-12-27 米：「用 E 地平線」）。
/// 天空的高度是算好的，字放大放不下時自己捲，不會壓到弧線；圓裡第一樣東西固定從 `buttonTop` 開始，
/// 所以待機的錄音鈕和錄音中的停止鈕疊在同一個位置。
struct HorizonLowLayout<Sky: View, Ground: View>: View {
    let horizon: HorizonContext
    let scene: HorizonScene
    @ViewBuilder let sky: Sky
    @ViewBuilder let ground: Ground

    var body: some View {
        let skyHeight = horizon.metrics.skyHeight(in: scene)
        VStack(spacing: .zero) {
            ScrollView {
                VStack(spacing: .zero) {
                    sky
                }
                .frame(maxWidth: .infinity, minHeight: skyHeight)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: skyHeight)
            ground
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, horizon.metrics.gapBelowSky(in: scene))
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Token.Space.screen)
        .reportsScene(scene, to: horizon)
    }
}
