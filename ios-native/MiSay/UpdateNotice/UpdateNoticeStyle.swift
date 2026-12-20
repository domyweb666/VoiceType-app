import SwiftUI

/// 提示卡與新功能頁的樣子，全部由 App 傳進來，模組自己不認得任何設計代號。
struct UpdateNoticeStyle {
    struct Colors {
        let textPrimary: Color
        let textSecondary: Color
        /// 次要按鈕的字、關閉鈕。
        let link: Color
        /// 主要按鈕的底與壓在上面的字。
        let accent: Color
        let onAccent: Color
        /// 頁面底、卡片底。
        let canvas: Color
        let surface: Color
    }

    struct Fonts {
        let pageTitle: Font
        let title: Font
        let body: Font
        let message: Font
    }

    struct Metrics {
        let tight: CGFloat
        let gap: CGFloat
        let padding: CGFloat
        let screenMargin: CGFloat
        let cardRadius: CGFloat
        let sheetRadius: CGFloat
        let minTap: CGFloat
    }

    let colors: Colors
    let fonts: Fonts
    let metrics: Metrics
    /// 給「減少動態效果」開著沒，回提示卡進出的動畫。
    let animation: (Bool) -> Animation
}
