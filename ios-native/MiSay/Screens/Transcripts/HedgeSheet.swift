import SwiftUI

/// 「核對數字」那張頁：一列一個數字，上面改寫稿、下面原篇，點了回稿子裡改。只列出來，不幫忙改。
struct HedgeSheet: View {
    let findings: [HedgeCheck.Finding]
    /// 要去改哪一個；這張頁自己收起來。
    let onEdit: (HedgeCheck.Finding) -> Void
    /// 看過了，不用再提醒。
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(findings) { row($0) }
                } footer: {
                    Text("點一列回稿子裡改。")
                        .font(Token.Fonts.footnote)
                }
                .listRowBackground(Token.Colors.rowBackground)
            }
            .scrollContentBackground(.hidden)
            .background(Token.Colors.groupedBackground)
            .navigationTitle("核對數字")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        onDone()
                        dismiss()
                    }
                    .tint(Token.Colors.link)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Token.Shape.radiusSheet)
    }

    /// 「標題・少了「大概」」
    static func caption(_ finding: HedgeCheck.Finding) -> String {
        let missing = "少了" + finding.missing.map { "「\($0)」" }.joined()
        return finding.isInTitle ? "標題・" + missing : missing
    }

    /// 數字粗體加底線，不只靠顏色（使用規則第 4 條）。
    static func attributed(_ excerpt: HedgeCheck.Excerpt) -> AttributedString {
        var word = AttributedString(excerpt.word)
        word.inlinePresentationIntent = .stronglyEmphasized
        word.underlineStyle = Text.LineStyle.single
        return AttributedString(excerpt.before) + word + AttributedString(excerpt.after)
    }

    private func row(_ finding: HedgeCheck.Finding) -> some View {
        Button {
            onEdit(finding)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: Token.Space.xs) {
                Text(Self.caption(finding))
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
                Text(Self.attributed(finding.excerpt))
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Colors.textPrimary)
                Text(AttributedString("原篇：") + Self.attributed(finding.original))
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: Token.Shape.minTap, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("回稿子裡改這個數字")
    }
}
