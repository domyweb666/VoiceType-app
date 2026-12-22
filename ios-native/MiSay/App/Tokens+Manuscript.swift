import SwiftUI

/// 稿子上的手感用的數字（2026-12-20 米：「開工」，依 12/20 交接）：補錄卡進去、這次的小結、
/// 字數目標細條、上次停在這裡。`Tokens.swift` 快到 300 行，只有數字的照 `Tokens+Waveform.swift` 拆出來；
/// 顏色用現成的 `Achievements.gold`、`Colors`，這裡不加色碼。
/// 設計代號抄本 `.uiux/05-設計代號/Tokens.swift` 不收這塊。
extension Token {
    enum Manuscript {
        /// 補錄的淡金底：從段落開頭展開、停一下、退掉（秒）
        static let expandSeconds = 0.35
        static let holdSeconds = 1.2
        static let fadeSeconds = 0.6
        /// 面板收掉、畫面捲到那段之後才展開，太早會看不到
        static let landingDelayMilliseconds = 300
        static let highlightOpacity: CGFloat = 0.28
        static let highlightRadius = DomyTokens.Radius.md // 12
        /// 淡金底比那段字上下多出這麼多
        static let highlightOutset = DomyTokens.Space.s1 // 4

        /// 稿子上的小標（「剛補的」「上次停在這裡」）。上下只留一點，才放得進一行空行
        static let labelOpacity: CGFloat = 0.45
        static let labelPaddingX = DomyTokens.Space.s2 // 8
        static let labelPaddingY: CGFloat = 2
        static let labelRadius = DomyTokens.Radius.sm
        /// 「上次停在這裡」兩邊的金線
        static let resumeLine: CGFloat = 1.5
        /// 打開時，上次停的地方放在畫面從上面數來幾成的高度：前面看得到剛寫的，後面看得到接著的
        static let resumeViewportShare: CGFloat = 0.35

        /// 「這次：刪了 8 個字…」停幾秒自己收
        static let recapSeconds: Double = 3

        /// 字數目標那條細條的粗細，與右邊那張小芋頭
        static let goalTrackHeight: CGFloat = 4
        static let stampSize: CGFloat = 40
        /// 貼好之後微微斜的，像手貼的
        static let stampRotation: Double = -8
        static let stampSeconds = 0.62
        static let stampBounce = 0.35
        static let stampFadeInSeconds = 0.1

        static let landed: SensoryFeedback = .impact(weight: .light) // 補錄接回來（面板早就收了）
        static let stamped: SensoryFeedback = .impact(weight: .medium) // 打字跨過字數目標

        /// 底下狀態條滑出來、滑回去；減少動態時不動
        static func strip(_ reduce: Bool) -> Animation? {
            reduce ? nil : .easeInOut(duration: Motion.modeSwitch)
        }

        static func goalFill(_ reduce: Bool) -> Animation? {
            reduce ? nil : .easeOut(duration: Motion.modeSwitch)
        }
    }
}
