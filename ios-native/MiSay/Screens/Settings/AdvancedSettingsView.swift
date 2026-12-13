import SwiftUI

/// 設定 →「進階」子頁：錄音、編輯框、診斷紀錄。2026-11-08 設定頁簡化時從第一層收進來，
/// 平常不用碰的放這裡。2026-11-26 米（QC-0014）：說明都拿掉。
/// 2026-11-26 照蔬菜家族規格：備份與清除所有資料搬到設定頁第一層的「資料」區。
struct AdvancedSettingsView: View {
    @Bindable private var settings = AppSettings.shared
    /// 這支手機跑不跑得了 Apple 本機轉錄，要問系統才知道；問到之前不出現。
    @State private var canUseApple = false
    @State private var isPreparingApple = false
    @State private var appleModelFailed = false

    var body: some View {
        Form {
            engineSection

            noiseReductionSection

            if #available(iOS 26.0, *) {
                airPodsSection
            }

            Section {
                Toggle("錄音中先整理只用 Wi-Fi", isOn: $settings.liveTranscriptionWiFiOnly)
            }
            .font(Token.Fonts.body)
            .listRowBackground(Token.Colors.rowBackground)

            Section {
                Toggle("錄音一直留著", isOn: $settings.keepsRecordingsForever)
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
        .task { canUseApple = await AppleTranscriber.isSupported() }
        .alert("語音模型下載不了", isPresented: $appleModelFailed) {
            Button("好") {}
        } message: {
            Text("轉錄照舊用 OpenAI。連上網路後再選一次。")
        }
    }

    /// 2026-12-09 米：「兩個並存，先比」。手機不支援就整區不出現；
    /// 已經選了 Apple 本機卻變成不支援時照樣出現，才換得回 OpenAI。
    @ViewBuilder
    private var engineSection: some View {
        if canUseApple || settings.transcriptionEngine == .appleOnDevice {
            Section {
                Picker("轉錄", selection: engineChoice) {
                    Text("OpenAI").tag(TranscriptionEngine.openAI)
                    Text("Apple 本機").tag(TranscriptionEngine.appleOnDevice)
                }
                .disabled(isPreparingApple)
                if isPreparingApple {
                    ProgressView("下載語音模型")
                }
            }
            .font(Token.Fonts.body)
            .listRowBackground(Token.Colors.rowBackground)
        }
    }

    /// 2026-12-12 米：「先做人聲處理」。進階的說明 11-26 都拿掉了（QC-0014），這列例外：
    /// 不講，不會知道控制中心多了「麥克風模式」可以切。
    private var noiseReductionSection: some View {
        Section {
            Toggle("降低背景噪音", isOn: $settings.reducesBackgroundNoise)
        } footer: {
            Text(Self.noiseReductionNote)
                .font(Token.Fonts.footnote)
        }
        .font(Token.Fonts.body)
        .listRowBackground(Token.Colors.rowBackground)
    }

    static let noiseReductionNote = "用 iPhone 內建的人聲處理，吵的地方聽得比較清楚。"
        + "打開後可以在控制中心的「麥克風模式」切成「人聲隔離」。下一段錄音開始生效。"

    /// 2026-12-13 米：「AirPods 高音質錄音也做一下」。高音質要 iOS 26，更舊的系統開了只會走通話音質，
    /// 所以只在 iOS 26 以上出現。跟上面那列一樣留說明：不講，不會知道舊款 AirPods 聽起來會變差。
    private var airPodsSection: some View {
        Section {
            Toggle("AirPods 高音質收音", isOn: $settings.usesAirPodsHighQuality)
        } footer: {
            Text(Self.airPodsNote)
                .font(Token.Fonts.footnote)
        }
        .font(Token.Fonts.body)
        .listRowBackground(Token.Colors.rowBackground)
    }

    static let airPodsNote = "戴著 AirPods 錄音時改用 AirPods 的麥克風。支援高音質的 AirPods 錄起來比較清楚，"
        + "舊款會用一般通話音質。想用 iPhone 麥克風就關掉。下一段錄音開始生效。"

    private var engineChoice: Binding<TranscriptionEngine> {
        Binding(
            get: { settings.transcriptionEngine },
            set: { choice in
                guard choice == .appleOnDevice else {
                    settings.transcriptionEngine = .openAI
                    return
                }
                Task { await switchToApple() }
            }
        )
    }

    /// 語音模型裝好才真的換過去：沒裝好就換，下一段錄音會整理不出來。
    private func switchToApple() async {
        isPreparingApple = true
        defer { isPreparingApple = false }
        do {
            try await AppleTranscriber.prepareModel()
            settings.transcriptionEngine = .appleOnDevice
        } catch {
            appleModelFailed = true
        }
    }

    /// 存的是「用新的」，畫面上問的是「用舊的」，所以反過來。
    private var usesOldEditor: Binding<Bool> {
        Binding(
            get: { !settings.usesPlainEditor },
            set: { settings.usesPlainEditor = !$0 }
        )
    }
}
