import SwiftUI
import VeggieKit

/// 設定（片 B3、F1～F5、G）。2026-11-08 米：設定頁要簡潔，照 iPhone 設定 App 的做法。
/// 2026-11-26 米：補上蔬菜家族共用的幾區，順序照準則 3-3：米說自己的（潤飾、進階、口述統計）→
/// 一般 → 資料 → 支援 → 關於 → 頁尾。頁尾取代原本的「版本」列。
/// 家族那幾區用 VeggieKit 的列（圖示＋名稱），米說自己的列還是系統的。改了馬上存（M7）。
/// 2026-11-14 照 domy-design：統計卡淡金底、潤飾方式改淡金膠囊。
/// 2026-12-15 米：「成就參考豆鍵，要有貼紙然後放在最上方」：最上面一張深紫成就卡，原本中段那一列拿掉。
/// 2026-12-21 米：口述統計搬到成就下面；「用 AI 整理和改寫」那個開關拿掉（第一次要送之前照樣問一次，`AIConsentSheet`）。
/// 2026-12-27 米：「要將自己填金鑰的部分拿掉了」：金鑰那列和金鑰頁拿掉，芋音 Plus 那區固定出現。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：深紫成就卡拿掉，拿到的貼紙站在弧線上；
/// 四個統計數字直接放在淡紫上，其他各區的白卡不動。
struct SettingsView: View {
    /// 用值推的子頁，`RootView` 直接把它放進 path（目的地也登記在那裡）。
    /// 2026-12-10：錄音頁的解鎖提示點了直接推到成就頁。
    enum Route: Hashable {
        case achievements
        /// 訂閱狀態頁。
        case plus
    }

    /// 天空裡的「拿到 8／13 張」：推成就頁（路徑在 `RootView`）。
    let onOpenAchievements: () -> Void

    @Bindable private var settings = AppSettings.shared
    @State private var stats: DictationStats?
    @State private var achievements = AchievementBoard(items: [], seen: [])
    /// 點了天空裡的一張貼紙：整頁蓋上來看大貼紙
    @State private var openedAchievement: AchievementProgress?
    @State private var plusRequest: PlusDeskRequest?

    var body: some View {
        Form {
            // 有貼紙時貼紙自己站在弧線上，不用再留空。
            HorizonSkySection(
                gap: achievements.skyStickers.isEmpty ? Token.Horizon.raisedGap : .zero
            ) {
                AchievementsEntry(
                    board: achievements,
                    onOpen: { openedAchievement = $0 },
                    onOpenAll: onOpenAchievements
                )
            }
            Group { sections }
                // 米 2026-11-27：卡片離螢幕邊太近，拉到畫面邊距 20。
                // 只套在天空以外的區：整張表一起縮的話，弧線會跟著變窄。
                .listSectionMargins(.horizontal, Token.Space.screen)
        }
        .veggieStyle(.misay)
        .font(Token.Fonts.body)
        .horizonPage()
        .navigationTitle("設定")
        // 2026-12-10 米：「標題文字拿掉」：不出大標，只留導覽列上一行小字。
        .navigationBarTitleDisplayMode(.inline)
        .plusDesk($plusRequest)
        // 換到這頁、從子頁返回都會跑：剛錄完一篇，回來就看得到。
        .onAppear { reload() }
        // 看完那張回來：「新」要拿掉。
        .fullScreenCover(item: $openedAchievement, onDismiss: reload) { item in
            AchievementDetailView(item: item, isFresh: achievements.isFresh(item))
        }
    }

    /// 弧線下面的各區。
    @ViewBuilder
    private var sections: some View {
        if let stats {
            // 四個數字直接放在淡紫上，不要白卡。
            Section {
                DictationStatsCard(stats: stats)
                    .listRowInsets(EdgeInsets())
            }
            .listRowBackground(Color.clear)
        }
        SettingsPlusSection { plusRequest = .plans }
        polishSection
        Section {
            NavigationLink("進階") {
                AdvancedSettingsView()
            }
        }
        .listRowBackground(Token.Colors.rowBackground)
        SettingsGeneralSection()
        BackupSection()
        // 準則 3-3：清除所有資料是「資料」區最後一列。自己一組，按不了時的那句話才不會跟備份的混在一起。
        EraseAllDataSection()
        SettingsSupportSection()
        SettingsAboutSection()
        UpdateNoticeTestSection(model: .misay, style: .misay)
    }

    private var polishSection: some View {
        Section {
            // 2026-11-08 米：提示詞不給改，改成二選一。2026-11-14 照 domy：右邊是膠囊，點了開選單。
            LabeledContent("潤飾方式") {
                Menu {
                    Picker("潤飾方式", selection: $settings.polishStyle) {
                        ForEach(PolishStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                } label: {
                    AccentCapsule {
                        Text(settings.polishStyle.title)
                        Image(systemName: "chevron.up.chevron.down")
                            .imageScale(.small)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("潤飾方式：\(settings.polishStyle.title)")
                .accessibilityHint("點兩下更改")
            }
            NavigationLink {
                VocabularyView()
            } label: {
                detailRow("自訂詞彙", value: "\(settings.vocabulary.count) 個")
            }
            Toggle("整理好自動複製", isOn: $settings.autoCopy)
                .tint(Token.Horizon.line)
        }
        .listRowBackground(Token.Colors.rowBackground)
    }

    /// 推入列右邊帶現況，讓人不用點進去就知道裡面有沒有東西。
    private func detailRow(_ title: String, value: String) -> some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(Token.Colors.textSecondary)
        } label: {
            Text(title)
        }
    }

    /// 讀不到文字稿就不顯示統計。
    private func reload() {
        let transcripts = (try? TranscriptStore().loadAll().transcripts) ?? []
        stats = transcripts.isEmpty ? nil : DictationStats(transcripts: transcripts)
        achievements = AchievementsView.loadBoard()
        Task { await PlusStore.shared.refreshStatus() }
    }
}
