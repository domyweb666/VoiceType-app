import SwiftUI

/// 「這篇一路長大」與改寫卡片的數字（2026-12-20 米：「開工」，依 12/20 交接）。
/// `Tokens.swift` 快到 SwiftLint 的檔案上限 300 行，照 `Tokens+Waveform.swift` 拆出來，只放數字。
extension Token {
    enum Growth {
        /// 折線那塊的高：看得出往上走就好，底下還要放幾列數字
        static let chartHeight: CGFloat = 72
        static let lineWidth: CGFloat = 2.5
        /// 線尾那顆金點，外面一圈跟線同色
        static let endDot: CGFloat = 12
        static let endDotLine: CGFloat = 2
        /// 改寫卡片最窄多寬：一排看得到兩張多，知道還能往旁邊滑
        static let cardMinWidth: CGFloat = 112
    }
}
