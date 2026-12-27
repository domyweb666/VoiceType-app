import SwiftUI
import VeggieKit

// 蔬菜家族共用元件（VeggieKit）在米說的那一份設定。
// 只有這個檔知道米說在家族裡的代號、信箱、網址；設定頁各區從這裡拿。

extension VeggieConfig {
    static let misay = VeggieConfig(
        name: "芋音",
        slug: "misay",
        // 分享給朋友時跟著送出。用上架文案推薦的副標 A（2026-12-20），副標改了這裡跟著換
        tagline: "講很久的想法，整理成能接著改的草稿",
        // Apple ID 還沒填：填了「在 App Store 給我們評分」那列才出現，分享的字也會換成下載連結
        appStoreID: nil,
        // VeggieKit README 的範例信箱，全家共用一個
        supportEmail: "charlie@domyweb.org",
        // 網頁還沒有：填了「隱私權政策」那列才出現，要跟 App Store Connect 填的同一頁
        privacyURL: nil
    )
}

extension VeggieStyle {
    /// 共用元件照米說的代號畫。套件的開關和列前面的小圖示共用 `accent`，
    /// 2026-12-27 跟著地平線一起改深紫（跟設定頁其他開關同色）
    static let misay = VeggieStyle(
        textPrimary: Token.Colors.textPrimary,
        textSecondary: Token.Colors.textSecondary,
        textTertiary: Token.Colors.textTertiary,
        accent: Token.Horizon.line,
        destructive: Token.Colors.danger,
        canvas: Token.Colors.groupedBackground,
        surface: Token.Colors.rowBackground,
        body: Token.Fonts.body,
        headline: Token.Fonts.rowTitle,
        subheadline: Token.Fonts.secondary,
        footnote: Token.Fonts.footnote,
        rowHeight: Token.Shape.minTap
    )

    /// 直接壓在淡紫上、沒有白卡墊著的那塊（設定頁頁尾）：平常的灰太淡，字和圖示都換深一點的。
    static let misayOnGround: VeggieStyle = {
        var style = misay
        style.textSecondary = Token.Horizon.groundSecondary
        style.textTertiary = Token.Horizon.groundSecondary
        return style
    }()
}
