import SwiftUI

/// 設定頁「芋音 Plus」與點數兩列（2026-12-25），站在原本 Claude 金鑰那列的位置，走芋音伺服器時才有。
/// 免費版按了開付費頁，訂了的人推進訂閱狀態頁。
struct SettingsPlusSection: View {
    let onOpenPlans: () -> Void

    var body: some View {
        let store = PlusStore.shared
        let summary = PlusSettingsSummary(
            subscription: store.subscription,
            status: store.isStatusCurrent ? store.status : nil
        )
        Section {
            if store.subscription == nil {
                plansButton(summary.plan)
            } else {
                NavigationLink(value: SettingsView.Route.plus) {
                    row("芋音 Plus", value: summary.plan)
                }
                .accessibilityIdentifier("settings-plus")
            }
            row(summary.allowanceTitle, value: summary.allowance)
                .accessibilityIdentifier("settings-plus-allowance")
        }
        .listRowBackground(Token.Colors.rowBackground)
    }

    private func plansButton(_ value: String) -> some View {
        Button(action: onOpenPlans) {
            HStack(spacing: Token.Space.s) {
                row("芋音 Plus", value: value)
                Image(systemName: "chevron.right")
                    .font(Token.Fonts.footnote.weight(.semibold))
                    .foregroundStyle(Token.Colors.textSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings-plus")
    }

    private func row(_ title: String, value: String) -> some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(Token.Colors.textSecondary)
        } label: {
            Text(title)
                .foregroundStyle(Token.Colors.textPrimary)
        }
    }
}
