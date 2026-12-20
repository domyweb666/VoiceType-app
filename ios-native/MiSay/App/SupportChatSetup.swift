import SwiftUI
import VeggieKit

/// 支援對話（`SupportChat/`）在芋音的那一份設定：app 代號、官網網址、芋音的顏色和字型。
/// 那一包是蔬菜家族共用的，不認得芋音的型別，值都從這裡傳進去。
enum SupportChatSetup {
    /// 網址寫錯時是 nil，設定頁就不出現那一列。
    static let config = URL(string: "https://domyweb.org").map {
        SupportChatConfig(
            appSlug: VeggieConfig.misay.slug,
            baseURL: $0,
            appName: VeggieConfig.misay.name
        )
    }

    /// 主色用深字（`link`），跟設定頁其他能按的東西同色。紅只給錄音鈕與主要動作，
    /// 拿來當泡泡底會跟「沒送出去」的紅混在一起，白字壓紅也只有 4.35:1。
    static let style = SupportChatStyle(
        canvas: Token.Colors.groupedBackground,
        surface: Token.Colors.rowBackground,
        surfaceMuted: Token.Colors.sunkenBackground,
        separator: Token.Colors.separator,
        fieldBorder: Token.Colors.textTertiary,
        accent: Token.Colors.link,
        onAccent: Token.Colors.onAccent,
        textPrimary: Token.Colors.textPrimary,
        textSecondary: Token.Colors.textSecondary,
        textDisabled: Token.Colors.textTertiary,
        destructive: Token.Colors.danger,
        titleFont: Token.Fonts.sectionTitle,
        bodyFont: Token.Fonts.body,
        footnoteFont: Token.Fonts.footnote
    )

    /// 設定頁那一列讀的未讀數。
    static let unreadKey = SupportChatUnread.storageKey(appSlug: VeggieConfig.misay.slug)

    /// 打開、回到前景時問一次有沒有新回覆；還沒送過訊息就不連網，問不到留著上次的數字。
    @MainActor
    static func refreshUnread() async {
        guard let config else {
            return
        }
        await SupportChatUnread.refresh(config: config)
    }
}
