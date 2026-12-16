import SwiftUI

/// 文字稿頁底下「AI」那顆升起來的面板（2026-12-15 米選文字稿頁 V2）：整篇要叫 AI 做的事收在這裡，
/// 上半五種改寫，下半這篇本身（看整篇、拆篇、再整理），右上「⋯」只剩這篇的資料。
/// 這張只負責選：點了交回詳情頁，等這張收好才開那件事自己的頁，兩張頁不疊著升。
struct TranscriptAIPanel: View {
    enum Choice {
        case rewrite(RewriteKind)
        /// 開改寫那張頁看改寫好的、改寫中的，不送新的。
        case rewrites
        case review
        case split
        case repolish
    }

    let canRewrite: Bool
    /// 「改寫（2 份）」「改寫中：電子報」；沒改寫過也沒在改是 nil，不出現。
    let rewritesTitle: String?
    /// 還沒有文字稿的篇沒有稿可以看、可以拆。
    let hasDraft: Bool
    let canReadDraft: Bool
    /// 沒有更強的潤飾可換是 nil，不出現。
    let repolishStyle: PolishStyle?
    let canRepolish: Bool
    let onChoose: (Choice) -> Void

    /// 一項都按不了，底下那顆就變淡。
    var hasEnabledItem: Bool {
        canRewrite || rewritesTitle != nil || (hasDraft && canReadDraft)
            || (repolishStyle != nil && canRepolish)
    }

    var body: some View {
        List {
            Section {
                ForEach(RewriteKind.allCases) { kindRow($0) }
                if let rewritesTitle {
                    actionRow(rewritesTitle, systemImage: "square.stack", choice: .rewrites)
                }
            } header: {
                header
            }
            .listRowBackground(Token.Colors.rowBackground)

            if hasDraft || repolishStyle != nil {
                Section {
                    draftRows
                } header: {
                    Text("這篇本身")
                }
                .listRowBackground(Token.Colors.rowBackground)
            }
        }
        .font(Token.Fonts.body)
        .scrollContentBackground(.hidden)
        .background(Token.Colors.groupedBackground)
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Token.Shape.radiusSheet)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Token.Space.xs) {
            Label {
                Text("整篇交給 AI")
                    .foregroundStyle(Token.Colors.textPrimary)
            } icon: {
                // 跟底下「AI」那顆同一個圖示（2026-12-16 換成魔法棒）
                Image(systemName: "wand.and.stars")
                    .foregroundStyle(Token.Colors.link)
            }
            .font(Token.Fonts.sectionTitle)
            .accessibilityAddTraits(.isHeader)
            Text("改寫成別的文體，會另外存一份")
                .font(Token.Fonts.footnote)
                .foregroundStyle(Token.Colors.textSecondary)
        }
        .textCase(nil)
        .padding(.bottom, Token.Space.s)
    }

    @ViewBuilder
    private var draftRows: some View {
        if hasDraft {
            actionRow(
                "請 AI 看整篇",
                systemImage: "text.magnifyingglass",
                detail: "下標題、看開頭",
                isEnabled: canReadDraft,
                choice: .review
            )
            actionRow("拆成幾篇", systemImage: "scissors", isEnabled: canReadDraft, choice: .split)
        }
        if let repolishStyle {
            actionRow(
                "再整理一次",
                systemImage: "arrow.clockwise",
                detail: "用「\(repolishStyle.title)」",
                isEnabled: canRepolish,
                choice: .repolish
            )
        }
    }

    /// 名稱粗字、說明一行灰字，跟改寫那張頁的五種同一套說明。
    private func kindRow(_ kind: RewriteKind) -> some View {
        Button {
            onChoose(.rewrite(kind))
        } label: {
            VStack(alignment: .leading, spacing: Token.Space.xs) {
                Text(kind.title)
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(Token.Colors.textPrimary)
                Text(kind.summary)
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            // 字色寫死了，按不了時系統不會自己變淡。
            .opacity(canRewrite ? 1 : Token.Motion.disabledOpacity)
        }
        .disabled(!canRewrite)
    }

    private func actionRow(
        _ title: String,
        systemImage: String,
        detail: String? = nil,
        isEnabled: Bool = true,
        choice: Choice
    ) -> some View {
        Button {
            onChoose(choice)
        } label: {
            HStack(spacing: Token.Space.m) {
                Label(title, systemImage: systemImage)
                    .foregroundStyle(Token.Colors.textPrimary)
                Spacer()
                if let detail {
                    Text(detail)
                        .font(Token.Fonts.secondary)
                        .foregroundStyle(Token.Colors.textSecondary)
                }
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
        }
        .disabled(!isEnabled)
    }
}
