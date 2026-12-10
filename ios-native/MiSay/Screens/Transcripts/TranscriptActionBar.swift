import SwiftUI

/// 文字稿頁底下自製的動作列（2026-12-10 米：「編輯文字頁下方的選單變成特製的」「文字編輯的選單很不明顯」）。
/// 以前藏在右上「⋯」與兩顆小圖示裡的四件常用事，攤在拇指搆得到的地方，每顆都寫字：
/// 複製、匯出、AI 改寫（紅底，最顯眼）、接著錄。打字時鍵盤升起來就收掉，換鍵盤上那排（`FormatBar`）。
struct TranscriptActionBar: View {
    let hasText: Bool
    let canRewrite: Bool
    let canRecord: Bool
    let rewriteLabel: String
    let onCopy: () -> Void
    let onExport: () -> Void
    let onRewrite: () -> Void
    let onRecord: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: .zero) {
            item("複製", systemImage: "doc.on.doc", action: onCopy)
                .disabled(!hasText)
                .accessibilityLabel("複製全文")
            item("匯出", systemImage: "square.and.arrow.up", action: onExport)
                .disabled(!hasText)
            item("AI 改寫", systemImage: "sparkles", isProminent: true, action: onRewrite)
                .disabled(!canRewrite)
                .accessibilityLabel(rewriteLabel)
            item("接著錄", systemImage: "mic.badge.plus", action: onRecord)
                .disabled(!canRecord)
        }
        .padding(.horizontal, Token.Space.s)
        .padding(.top, Token.Space.s)
        .background(Token.Colors.rowBackground)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Token.Colors.separator)
                .frame(height: Token.Shape.hairline)
                .accessibilityHidden(true)
        }
    }

    private func item(
        _ title: String,
        systemImage: String,
        isProminent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ActionBarItemLabel(title: title, systemImage: systemImage, isProminent: isProminent)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

/// 一顆的長相：圖示在上、字在下。按不了時整顆變淡（讀 `isEnabled`，`.disabled` 加在外面的鈕上）。
private struct ActionBarItemLabel: View {
    let title: String
    let systemImage: String
    let isProminent: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(spacing: Token.Space.xs) {
            Image(systemName: systemImage)
                .font(Token.Fonts.rowTitle)
                .foregroundStyle(isProminent ? Token.Colors.actionInk : Token.Colors.textPrimary)
                .frame(
                    width: Token.Shape.actionBarIconWidth,
                    height: Token.Shape.actionBarIconHeight
                )
                .background(
                    isProminent ? Token.Colors.actionFill : Token.Colors.sunkenBackground,
                    in: Capsule()
                )
            Text(title)
                .font(Token.Fonts.footnote)
                .foregroundStyle(isProminent ? Token.Colors.link : Token.Colors.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: Token.Shape.minTap)
        .contentShape(Rectangle())
        .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
    }
}

/// 鍵盤上那排右邊的「AI 改這段」（2026-12-10 米：要顯眼）：紅底膠囊、寫字，沒選字時變淡。
/// 兩種編輯框的「改這段」選單共用這個當外觀。
struct AIPassageLabel: View {
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Label("AI 改這段", systemImage: "sparkles")
            .labelStyle(.titleAndIcon)
            .font(Token.Fonts.callout)
            .foregroundStyle(Token.Colors.actionInk)
            .padding(.horizontal, Token.Space.m)
            .frame(height: Token.Shape.actionBarIconHeight)
            .background(Token.Colors.actionFill, in: Capsule())
            .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
            .accessibilityHint(isEnabled ? "" : "先選一段字")
    }
}
