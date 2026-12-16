import SwiftUI

/// 文字稿頁底下自製的動作列（2026-12-10 米：「編輯文字頁下方的選單變成特製的」「文字編輯的選單很不明顯」）。
/// 以前藏在右上「⋯」與兩顆小圖示裡的四件常用事，攤在拇指搆得到的地方，每顆都寫字：
/// 複製、匯出、AI 改寫（紅底，最顯眼）、接著錄。打字時鍵盤升起來就收掉，換鍵盤上那排（`FormatBar`）。
/// 2026-12-15 米選文字稿頁 V2：第三顆改叫「AI」，開面板（`TranscriptAIPanel`），改寫、看整篇、拆篇、再整理都在裡面。
/// 2026-12-15 米：「圖1下方的選單排版我覺得很醜，你優化一下」：原本整條白底、上緣細線、四欄一樣寬，
/// 每欄一顆粗膠囊，像 Android 的分頁列，四顆一樣重，看不出哪顆是主要的。改成浮在頁面上的兩顆：
/// 左邊一顆工具膠囊裝三個工具（圖示在上、小字在下，沒有各自的底，像 iOS 26 的分頁列），
/// 右邊分開一顆紅色「AI」，主要動作一眼就分得出來。工具膠囊在 iOS 26 用系統的玻璃，
/// 舊系統用白底、細框、淡淡一層陰影（頁面本身是白的，沒有框跟陰影就看不出邊）。
struct TranscriptActionBar: View {
    let hasText: Bool
    /// 面板裡至少一項按得下去。
    let canUseAI: Bool
    let canRecord: Bool
    let onCopy: () -> Void
    let onExport: () -> Void
    let onAI: () -> Void
    let onRecord: () -> Void

    var body: some View {
        // 撐成一樣高：紅色那顆跟著工具膠囊的高（字放大時工具膠囊會長高）。
        HStack(spacing: Token.Space.m) {
            toolCapsule
            aiButton
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Token.Space.screen)
        .padding(.top, Token.Space.s)
    }

    private var toolCapsule: some View {
        capsuleBackground(
            HStack(spacing: .zero) {
                tool("複製", systemImage: "doc.on.doc", action: onCopy)
                    .disabled(!hasText)
                    .accessibilityLabel("複製全文")
                tool("匯出", systemImage: "square.and.arrow.up", action: onExport)
                    .disabled(!hasText)
                tool("接著錄", systemImage: "mic.badge.plus", action: onRecord)
                    .disabled(!canRecord)
            }
            .padding(.horizontal, Token.Space.s)
        )
    }

    private var aiButton: some View {
        Button(action: onAI) {
            AIButtonLabel()
        }
        .buttonStyle(.plain)
        .disabled(!canUseAI)
        .accessibilityLabel("整篇交給 AI")
    }

    private func tool(
        _ title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ToolLabel(title: title, systemImage: systemImage)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func capsuleBackground(_ tools: some View) -> some View {
        if #available(iOS 26, *) {
            tools.glassEffect(.regular, in: Capsule())
        } else {
            // 陰影掛在底下那顆膠囊上，不掛在整顆上：掛在整顆上連圖示和字都會有影子。
            tools.background {
                Capsule()
                    .fill(Token.Colors.rowBackground)
                    .overlay {
                        Capsule()
                            .strokeBorder(Token.Colors.separator, lineWidth: Token.Shape.hairline)
                    }
                    .shadow(
                        color: Token.Colors.shadow.opacity(Token.Elevation.actionBarShadowOpacity),
                        radius: Token.Elevation.actionBarShadowRadius,
                        y: Token.Elevation.actionBarShadowY
                    )
            }
        }
    }
}

/// 工具膠囊裡的一格：圖示在上、小字在下。三個圖示高矮不一，放進一樣高的格子，下面的字才對得齊。
/// 按不了時整格變淡（讀 `isEnabled`，`.disabled` 加在外面的鈕上）。
private struct ToolLabel: View {
    let title: String
    let systemImage: String
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .headline) private var glyphHeight = Token.Shape.actionBarGlyph

    var body: some View {
        VStack(spacing: Token.Space.xs) {
            Image(systemName: systemImage)
                .font(Token.Fonts.rowTitle)
                .frame(height: glyphHeight)
            Text(title)
                .font(Token.Fonts.actionBarLabel)
                .lineLimit(1)
        }
        .foregroundStyle(Token.Colors.link)
        .frame(minWidth: Token.Shape.minTap, maxWidth: .infinity, minHeight: Token.Shape.minTap)
        .padding(.vertical, Token.Space.s)
        .contentShape(Rectangle())
        .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
    }
}

/// 右邊分開的紅色主要按鈕，每個系統版本都是紅膠囊白字。高度由外面撐成跟工具膠囊一樣。
private struct AIButtonLabel: View {
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        // 2026-12-16 米：「我覺得要不改為圖2的魔法棒」，跟「潤飾這段」同一支魔法棒
        Label("AI", systemImage: "wand.and.stars")
            .labelStyle(.titleAndIcon)
            .font(Token.Fonts.rowTitle)
            .foregroundStyle(Token.Colors.actionInk)
            .lineLimit(1)
            // 左右留寬一點，看起來是一顆膠囊，不是一團圓
            .padding(.horizontal, Token.Space.xl)
            .frame(
                minWidth: Token.Shape.minTap,
                minHeight: Token.Shape.minTap,
                maxHeight: .infinity
            )
            .background(Token.Colors.actionFill, in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
    }
}

/// 鍵盤上那排右邊的「潤飾這段」（2026-12-10 米：要顯眼）：寫字的膠囊，沒選字時變淡。
/// 2026-12-15 米選 V2：紅底留給底下「AI」那顆，這顆改成描邊、底透明，名字改「潤飾這段」（做的事沒變）。
/// 兩種編輯框的「改這段」選單共用這個當外觀。
struct AIPassageLabel: View {
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Label("潤飾這段", systemImage: "wand.and.stars")
            .labelStyle(.titleAndIcon)
            .font(Token.Fonts.callout)
            .foregroundStyle(Token.Colors.link)
            .padding(.horizontal, Token.Space.m)
            .frame(height: Token.Shape.actionBarIconHeight)
            .overlay {
                Capsule()
                    .strokeBorder(Token.Colors.link, lineWidth: Token.Shape.hairline)
            }
            .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
            .accessibilityHint(isEnabled ? "" : "先選一段字")
    }
}
