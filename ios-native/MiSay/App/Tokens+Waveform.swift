import SwiftUI

/// 錄音聲波的數字。原本寫在 `Tokens.swift`，2026-12-15 把 ach-stickers 合進 ui-030 時，
/// 兩邊各加一塊（聲波、成就），合起來超過 SwiftLint 的檔案上限 300 行，所以拆出來。
/// 成就那塊有寫死的顏色與字級，提交檢查只准留在 `Tokens.swift`，搬的是這塊（只有數字）。
/// 設計代號抄本 `.uiux/05-設計代號/Tokens.swift` 不收這塊。
extension Token {
    /// 錄音聲波（2026-12-15 米：「中間的那個音波，有沒有比較好看的呈現方式」）：四款比較稿選 B，
    /// 中間往兩邊的對稱粗條。整排跟著現在的音量一起長高變矮，中間高兩邊低；不講時縮成中間一小撮矮條。
    /// 數字照比較稿（.uiux/12-0.3.2介面/音波四款.html，不進 git）調出來，改了要回比較稿看一次。
    enum Waveform {
        static let barCount = 31 // 奇數，中間正好一根
        /// 小於這個音量當沒聲音（房間的底噪），條才不會一直抖
        static let noiseGate = 0.02
        /// 音量開這個次方再畫：講話大多落在 0.1～0.5，直接畫太矮
        static let loudnessCurve = 0.65
        /// 衝上去馬上到，退下來每一格（1/20 秒）剩這麼多，條不會一下有一下沒有
        static let release = 0.8
        /// 每離中間一根，紋路往前取 1.5 格的音量，整排才不會一樣高
        static let historyStep = 1.5
        /// 紋路最少佔幾成：那一格剛好沒聲音的條也不會掉到底，整排不會斷成好幾塊
        static let textureFloor = 0.55
        /// 算紋路時「最近最大聲」的下限，很小聲時紋路不會被放大成亂跳
        static let texturePeakFloor = 0.05
        /// 最邊邊那根最多長到中間的幾成（中間是 1，往兩邊照 cos² 變小）
        static let edgeReach = 0.08
        /// 不講時中間那一撮：佔半邊的幾成、中間那根多高
        static let restSpan = 0.42
        static let restPeak: CGFloat = 20
        /// 比這矮的條淡一點，從無到有慢慢浮出來，邊邊不會變成一排點
        static let fadeHeight: CGFloat = 16
    }
}
