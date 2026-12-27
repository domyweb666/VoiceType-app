import SwiftUI

/// 隱私頁的「以前存的金鑰」（2026-12-27，從拿掉的金鑰頁搬來）：真的存著才出現，刪完就消失。
struct OldAPIKeysSection: View {
    static let title = "以前存的金鑰"
    static let note = "芋音現在不用自己的金鑰了，留在這支手機裡的可以刪掉。"

    @Binding var keys: OldAPIKeys
    @State private var isConfirming = false

    var body: some View {
        Section {
            Button("刪除金鑰", role: .destructive) {
                isConfirming = true
            }
            .font(Token.Fonts.body)
            .tint(Token.Colors.danger)
            .accessibilityIdentifier("privacy-delete-old-keys")
            .confirmationDialog(
                "刪除以前存的金鑰？",
                isPresented: $isConfirming,
                titleVisibility: .visible
            ) {
                Button("刪除金鑰", role: .destructive) { keys.delete() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("只刪掉這支手機上存的。要讓金鑰失效，到 Anthropic 或 OpenAI 後台撤銷。")
            }
        } header: {
            Text(Self.title)
        } footer: {
            if keys.deleteFailed {
                Text("沒刪掉，金鑰還在這支手機上。再按一次試試。")
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.danger)
            } else {
                Text(Self.note)
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
        }
        .listRowBackground(Token.Colors.rowBackground)
    }
}
