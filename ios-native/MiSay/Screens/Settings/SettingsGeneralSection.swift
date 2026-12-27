import SwiftUI
import VeggieKit

/// 設定頁「一般」區（蔬菜家族共用規格）：觸覺回饋、產品更新（2026-12-20 交接）。
/// 米說只有繁中、不發提醒通知，所以沒有語言、通知兩列（準則 3-4：現在能用的才放）。
/// 2026-12-10 App 固定一種外觀，外觀那列拿掉；2026-12-15 改固定淺色（`MiSayApp`）。
struct SettingsGeneralSection: View {
    @AppStorage(VeggieHaptics.storageKey) private var isHapticsOn = true
    @Bindable private var updateNotice = UpdateNoticeModel.misay

    var body: some View {
        Section {
            VeggieToggleRow(
                icon: "iphone.radiowaves.left.and.right",
                title: VeggieText.haptics,
                isOn: $isHapticsOn
            )
            .accessibilityIdentifier("settings-haptics")
            VeggieToggleRow(
                icon: "bell.badge.fill",
                title: "產品更新",
                isOn: $updateNotice.isEnabled
            )
            .accessibilityIdentifier("settings-product-updates")
        } header: {
            Text(VeggieText.general)
                .foregroundStyle(Token.Horizon.groundSecondary)
        }
        .listRowBackground(Token.Colors.rowBackground)
    }
}
