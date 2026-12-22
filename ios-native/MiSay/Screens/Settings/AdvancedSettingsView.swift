import SwiftUI

/// 設定 →「進階」子頁：錄音、編輯框、診斷紀錄。2026-11-08 設定頁簡化時從第一層收進來，
/// 平常不用碰的放這裡。2026-11-26 米（QC-0014）：說明都拿掉。
/// 2026-12-21「錄音一直留著」補回一句：錄音會被清掉，要讓人知道。
/// 2026-12-10 轉錄只剩 iPhone 內建，「轉錄」那個選項拿掉；語音模型第一次轉錄時自己下載。
/// 2026-11-26 照蔬菜家族規格：備份與清除所有資料搬到設定頁第一層的「資料」區。
struct AdvancedSettingsView: View {
    @Bindable private var settings = AppSettings.shared

    static let keepsRecordingsNote = "整理好的稿，錄音最多留 7 天。"
        + "按過「先不要」之後，只有口語稿的錄音也是 7 天後清，想留就打開這個。"

    var body: some View {
        Form {
            Section {
                Toggle("錄音降噪", isOn: $settings.reducesNoise)
            }
            .font(Token.Fonts.body)
            .listRowBackground(Token.Colors.rowBackground)

            airPodsSection

            Section {
                Toggle("錄音中先整理只用 Wi-Fi", isOn: $settings.liveTranscriptionWiFiOnly)
            }
            .font(Token.Fonts.body)
            .listRowBackground(Token.Colors.rowBackground)

            Section {
                Toggle("錄音一直留著", isOn: $settings.keepsRecordingsForever)
            } footer: {
                Text(Self.keepsRecordingsNote)
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
            .font(Token.Fonts.body)
            .listRowBackground(Token.Colors.rowBackground)

            Section {
                Toggle("用舊的編輯框", isOn: usesOldEditor)
            }
            .font(Token.Fonts.body)
            .listRowBackground(Token.Colors.rowBackground)

            Section {
                ShareLink(
                    item: DiagnosticFile(),
                    preview: SharePreview(DiagnosticFile.fileName)
                ) {
                    Text("匯出診斷紀錄")
                }
                .tint(Token.Colors.link)
            }
            .font(Token.Fonts.body)
            .listRowBackground(Token.Colors.rowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Token.Colors.groupedBackground)
        .navigationTitle("進階")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// 2026-12-13 米：「AirPods 高音質錄音也做一下」。
    /// 留一句說明：不講，不會知道舊款 AirPods 聽起來會變差。
    private var airPodsSection: some View {
        Section {
            Toggle("AirPods 高音質收音", isOn: $settings.usesAirPodsHighQuality)
        } footer: {
            Text(Self.airPodsNote)
                .font(Token.Fonts.footnote)
                .foregroundStyle(Token.Colors.textSecondary)
        }
        .font(Token.Fonts.body)
        .listRowBackground(Token.Colors.rowBackground)
    }

    static let airPodsNote = "戴著 AirPods 錄音時用 AirPods 的麥克風。支援高音質的 AirPods 錄起來比較清楚，"
        + "舊款會用一般通話音質。下一段錄音開始生效。"

    /// 存的是「用新的」，畫面上問的是「用舊的」，所以反過來。
    private var usesOldEditor: Binding<Bool> {
        Binding(
            get: { !settings.usesPlainEditor },
            set: { settings.usesPlainEditor = !$0 }
        )
    }
}
