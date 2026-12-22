import SwiftUI

/// 錄音聲波的數字。原本寫在 `Tokens.swift`，2026-12-15 把 ach-stickers 合進 ui-030 時，
/// 兩邊各加一塊（聲波、成就），合起來超過 SwiftLint 的檔案上限 300 行，所以拆出來。
/// 成就那塊有寫死的顏色與字級，提交檢查只准留在 `Tokens.swift`，搬的是這塊（只有數字）。
/// 設計代號抄本 `.uiux/05-設計代號/Tokens.swift` 不收這塊。
extension Token {
    /// 錄音聲波（2026-12-15 米：「中間的那個音波，有沒有比較好看的呈現方式」）：四款比較稿先做了 B，
    /// 米看完說「錄音畫面選C」：三條平滑的曲線疊在一起，波高跟著現在的音量，一直往旁邊流。
    /// 數字照比較稿（.uiux/12-0.3.2介面/音波四款.html，不進 git），改了要回比較稿看一次。
    /// 稿子動態版的 C 跟首頁小卡共用狀態，錄音中每格被歸零、只畫到 0.18 倍高；這裡照靜態圖畫滿高。
    enum Waveform {
        /// 小於這個音量當沒聲音（房間的底噪），線才不會一直抖
        static let noiseGate = 0.02
        /// 音量開這個次方再畫：講話大多落在 0.1～0.5，直接畫太矮
        static let loudnessCurve = 0.65
        /// 衝上去馬上到，退下來每一格（1/20 秒）剩這麼多，波不會一下有一下沒有
        static let release = 0.8
        /// 現在的音量只看最近 8 格：再舊的乘完 `release` 剩不到兩成，看了也沒差
        static let loudnessWindow = 8
        /// 波高往現在的音量靠：稿子每格（1/60 秒）靠近 18%。照經過的時間換算，一秒畫幾次都一樣快
        static let easingPerFrame = 0.18
        static let easingFrameRate: Double = 60
        /// 流動時一秒最多畫幾次：要一直重畫很耗電（比較稿：錄一小時很耗電），先 30，要更順改 60
        static let framesPerSecond: Double = 30
        /// 沒聲音時的波高（佔可用高度）：留一點點起伏，不是死平的一條
        static let restAmplitude = 0.015
        /// 上下各留這麼多：波峰最高時，連線寬也不會碰到邊被切掉
        static let edgeInset: CGFloat = 6
        /// 每隔幾點取一個點連成線：再密也看不出差別，只是多算
        static let sampleStep: CGFloat = 2
        /// 整寬換成 -2～2 來算，兩端用 (4 ÷ (4 + u⁴))⁴ 壓成平線：起伏集中在中間，兩端收得乾淨
        static let graphHalfWidth = 2.0
        static let envelopeFactor = 4.0
        /// 稿子把每條線的 `speed` 再乘 2；分開寫，三條線的數字才對得上比較稿
        static let flowSpeedScale = 2.0
        /// 三條線由後往前畫，越前面越濃越粗；流的方向一正一負，三條才不會一起往同一邊跑
        static let curves = [
            WaveCurve(peakShare: 0.45, frequency: 2.1, speed: 2.4, opacity: 0.22, lineWidth: 1.4),
            WaveCurve(peakShare: 0.7, frequency: 1.2, speed: -1.3, opacity: 0.42, lineWidth: 1.8),
            WaveCurve(peakShare: 1.0, frequency: 1.6, speed: 1.7, opacity: 1.0, lineWidth: 2.6),
        ]
    }

    /// 聲波其中一條線的樣子（`Waveform.curves`）
    struct WaveCurve {
        /// 波高是整條聲波波高的幾成（最前面那條是 1）
        let peakShare: Double
        /// 起伏多密：sin 裡乘 π 的那個數
        let frequency: Double
        /// 往旁邊流多快，負的往反方向
        let speed: Double
        let opacity: Double
        let lineWidth: CGFloat
    }
}
