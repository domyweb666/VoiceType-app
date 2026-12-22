import SwiftUI

// 更新提示模組（`UpdateNotice/`）在芋音的那一份設定：只有這個檔同時認得模組和芋音自己的型別。

extension UpdateNoticeConfig {
    static let misay = UpdateNoticeConfig(
        appName: "芋音",
        bundleID: "org.domyweb.misay",
        country: "tw",
        keyPrefix: "updateNotice",
        currentVersion: UpdateNoticeConfig.runningVersion
    )
}

extension UpdateNoticeModel {
    /// 整個 App 共用一份：最外層顯示提示，設定頁的開關和測試區也改同一份。
    static let misay = UpdateNoticeModel(config: .misay)

    /// 以前用過芋音：看過第一次整理的說明，或存過文字稿（垃圾桶裡的也算）。
    /// 讀不到存檔代表檔在、一時打不開，不是新裝的。
    static func hasUsedMiSayBefore() -> Bool {
        if AppSettings.shared.hasSeenCostNotice {
            return true
        }
        let store = TranscriptStore()
        do {
            return try !store.listedIDs().isEmpty || !store.trashedIDs().isEmpty
        } catch {
            DiagnosticLog.shared.record("更新提示：看不出有沒有用過 \(type(of: error))")
            return true
        }
    }
}

extension UpdateNoticeStyle {
    static let misay = UpdateNoticeStyle(
        colors: Colors(
            textPrimary: Token.Colors.textPrimary,
            textSecondary: Token.Colors.textSecondary,
            link: Token.Colors.link,
            accent: Token.Colors.accent,
            onAccent: Token.Colors.onAccent,
            canvas: Token.Colors.groupedBackground,
            surface: Token.Colors.rowBackground
        ),
        fonts: Fonts(
            pageTitle: Token.Fonts.largeTitle,
            title: Token.Fonts.rowTitle,
            body: Token.Fonts.body,
            message: Token.Fonts.secondary
        ),
        metrics: Metrics(
            tight: Token.Space.xs,
            gap: Token.Space.m,
            padding: Token.Space.l,
            screenMargin: Token.Space.screen,
            cardRadius: Token.Shape.radiusRow,
            sheetRadius: Token.Shape.radiusSheet,
            minTap: Token.Shape.minTap
        ),
        animation: Token.Motion.sheetRise
    )
}
