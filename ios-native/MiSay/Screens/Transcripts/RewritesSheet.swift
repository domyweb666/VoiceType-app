import SwiftUI

/// W1「改寫成其他格式」那張頁（2026-11-09）：上面六種格式，按一種就改寫；下面是改寫好的。
/// Y5：改寫好的是自己的一篇，點了收起這張頁、打開那篇去改（列在 `RewritesSheet+Finished`）。
/// 送出與存檔在詳情頁（`TranscriptDetailView+Rewrite`），這張頁收起來改寫照樣做完、存好。
/// W2：最上面一格補充要求，可以不填，只用在這次改寫。
struct RewritesSheet: View {
    /// 會送出去的那份，點數照它算。
    let text: String
    /// 從這篇改寫來的，新的在前。
    let derived: [Transcript]
    /// 以前存在這篇底下的，舊的在前。
    let rewrites: [TranscriptRewrite]
    let rewritingKind: RewriteKind?
    let failure: String?
    @Binding var instruction: String
    /// 最後一個是按的時候那一列寫的點數。
    let onRewrite: (RewriteKind, String?, Int?) -> Void
    let onCancel: () -> Void
    let onOpen: (Transcript) -> Void
    let onDeleteDerived: (Transcript) -> Void
    let onEdit: (TranscriptRewrite) -> String?
    let onDelete: (TranscriptRewrite) -> Void

    @Environment(\.dismiss) private var dismiss
    @State var deleteCount = 0
    @State private var consentRequest: AIConsentRequest?
    @State private var plusRequest: PlusDeskRequest?

    private var quote: PlusQuote {
        .current
    }

    var body: some View {
        let points = quote.points(for: .rewrite, text: text)
        NavigationStack {
            List {
                if let notice = quote.notice(costs: [points]) {
                    Section {
                        PlusQuoteNotice(notice: notice) { plusRequest = .plans }
                    }
                    .listRowBackground(Token.Colors.rowBackground)
                }

                Section {
                    TextField("例如：保留我舉的例子、用大白話", text: $instruction, axis: .vertical)
                        .lineLimit(1 ... 4)
                } header: {
                    Text("補充要求（可以不填）")
                } footer: {
                    instructionFooter
                }
                .listRowBackground(Token.Colors.rowBackground)

                Section {
                    ForEach(RewriteKind.allCases) { kindRow($0, points: points) }
                } header: {
                    Text("改寫成")
                } footer: {
                    footer
                }
                .listRowBackground(Token.Colors.rowBackground)

                if !derived.isEmpty || !rewrites.isEmpty {
                    finishedSection
                }
            }
            .font(Token.Fonts.body)
            .scrollContentBackground(.hidden)
            .background(Token.Colors.groupedBackground)
            .sensoryFeedbackIfEnabled(Token.Haptics.deleted, trigger: deleteCount)
            .navigationTitle("改寫成…")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: TranscriptRewrite.self) { rewrite in
                RewriteTextView(
                    rewrite: rewrite,
                    canEdit: rewritingKind == nil,
                    onEdit: onEdit
                )
            }
            .toolbar { toolbarContent }
        }
        .presentationDetents([.large])
        .presentationCornerRadius(Token.Shape.radiusSheet)
        .aiConsentPrompt($consentRequest)
        .plusDesk($plusRequest)
        .task { await PlusStore.shared.refreshStatus() }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if rewritingKind != nil {
            ToolbarItem(placement: .cancellationAction) {
                Button("停止改寫", action: onCancel)
                    .tint(Token.Colors.link)
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("完成") { dismiss() }
                .tint(Token.Colors.link)
        }
    }

    /// 改寫中那一種右邊轉圈，其他種先按不下去（一次只改寫一種）。
    private func kindRow(_ kind: RewriteKind, points: Int?) -> some View {
        let isEnabled = quote.canAfford(points)
        return Button {
            guard !quote.needsPlan else {
                plusRequest = .plans
                return
            }
            AIConsentRequest.ask(in: $consentRequest) {
                onRewrite(kind, RewriteKind.cleanedInstruction(instruction), points)
            }
        } label: {
            HStack(spacing: Token.Space.m) {
                VStack(alignment: .leading, spacing: Token.Space.xs) {
                    Text(kind.title)
                        .foregroundStyle(Token.Colors.textPrimary)
                        .accessibilityLabel(quote.spoken(kind.title, points: points))
                    Text(rewritingKind == kind ? "改寫中，長的稿子要一兩分鐘" : kind.summary)
                        .font(Token.Fonts.secondary)
                        .foregroundStyle(Token.Colors.textSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer()
                if rewritingKind == kind {
                    ProgressView()
                } else if let badge = quote.badge(points) {
                    PlusQuoteBadge(text: badge)
                }
            }
            .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
        }
        .disabled(rewritingKind != nil || isInstructionTooLong || !isEnabled)
    }

    private var isInstructionTooLong: Bool {
        instruction.trimmingCharacters(in: .whitespacesAndNewlines).count > RewriteKind
            .maxInstructionCharacters
    }

    /// 太長時講現在幾個字，六種先按不下去；平常講清楚只管這一次。
    private var instructionFooter: some View {
        Text(Self
            .instructionNote(characters: instruction.trimmingCharacters(in: .whitespacesAndNewlines)
                .count))
            .font(Token.Fonts.footnote)
            .foregroundStyle(isInstructionTooLong ? Token.Colors.danger : Token.Colors
                .textSecondary)
    }

    static func instructionNote(characters: Int) -> String {
        guard characters > RewriteKind.maxInstructionCharacters else {
            return "只用在這次改寫，你的潤飾方式不會變。"
        }
        return "補充要求最多 \(RewriteKind.maxInstructionCharacters) 字，現在 \(characters) 字。"
    }

    private static let savingNote = "改寫會另外存成一篇，你的文字稿不會動。"
    /// 只有用自己金鑰的人要付 Claude 的錢。
    private static let costNote = "每改寫一次，會用到一點 Claude 的費用。"

    /// 失敗講原因（紅字只給失敗）；平常講清楚文字稿不會動、每次都會花一點錢。
    private var footer: some View {
        VStack(alignment: .leading, spacing: Token.Space.xs) {
            if let failure {
                Text(failure)
                    .foregroundStyle(Token.Colors.danger)
            }
            Text(quote.isServer ? Self.savingNote : Self.savingNote + Self.costNote)
                .foregroundStyle(Token.Colors.textSecondary)
        }
        .font(Token.Fonts.footnote)
    }
}
