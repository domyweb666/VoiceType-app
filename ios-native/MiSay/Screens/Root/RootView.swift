import SwiftUI

/// App 最外層：底部 iOS 原生分頁列，文字稿｜錄音｜設定，打開停在錄音。每頁自己一疊 NavigationStack。
/// 2026-12-22 米：「介面還是改為ios原生選單」。以前試過左右滑、自畫膠囊、頂上兩顆鈕，經過見 git 紀錄。
/// 錄音中、打開一篇稿子、選取要合併的篇時分頁列收起來，由那幾頁自己寫（`toolbarVisibility`）。
struct RootView: View {
    @State private var page = RootPage.home
    /// 剛從哪一頁切回錄音頁，錄音頁看完就清掉。
    @State private var arrivedFrom: RootPage?
    /// 錄音頁推進去的待轉錄清單。
    @State private var isPendingShown = false
    @State private var settingsPath: [SettingsView.Route] = []
    /// 換一個就整疊重建：停在「進階」這種子頁時去設定金鑰，不會疊在它上面。
    @State private var settingsStackID = UUID()
    /// 錄音面板「打開這篇」要推的那一篇。
    @State private var openingTranscript: Transcript?
    /// 換一個就重建清單頁，讓它照 `openingTranscript` 推進去；同一篇連開兩次也推得進去。
    @State private var transcriptsStackID = UUID()
    @Environment(TranscriptionQueue.self) private var queue
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Recorder.self) private var recorder
    /// K7：從語音備忘錄分享進來之後要講的那句。
    @State private var importMessage: String?
    @State private var isImporting = false
    /// 首頁正換成錄音那一套。放這層是因為開錄那一刻錄音面板還沒報到，更新提示要先知道讓路。
    @State private var isRecordingShown = false

    var body: some View {
        pages
            .updateNotice(
                .misay,
                style: .misay,
                canPresent: canShowUpdateNotice,
                isAtHome: page == .home
            )
            .plusUpkeep(onOpenStatus: openPlusStatus)
            // S4-3：點了「文字稿好了」通知。冷啟動時 id 在畫面出來前就到了，onChange 看不到，要 onAppear 補。
            .onAppear { openFromNotification(NotificationRouter.shared.openTranscriptID) }
            // 2026-11-24：打開、回到前景時清一次過期的垃圾桶，再看要不要自動備份、支援對話有沒有新回覆。
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active {
                    deleteExpiredTrash()
                    Task { await AutoBackup.shared.runIfDue() }
                    // 走芋音伺服器時手機不直接連 Anthropic，存過金鑰也不問。
                    if PlusStore.shared.route == .ownKey {
                        Task { await ModelCatalog().refreshIfDue() }
                    }
                    Task { await SupportChatSetup.refreshUnread() }
                }
            }
            .onChange(of: NotificationRouter.shared.openTranscriptID) { _, id in
                openFromNotification(id)
            }
            // K7：語音備忘錄、檔案 App 用「分享 → 米說」送進來的音檔。收進待轉錄，回到錄音頁看得到那一列。
            .onOpenURL { url in
                // 正在錄就不換頁：在編輯頁上錄的，換頁會把錄音面板拆掉，麥克風還開著。
                if !recorder.isRecording {
                    showHome()
                }
                isImporting = true
                Task {
                    importMessage = await ImportAudioImporter.importAndStart(url, queue: queue)
                    isImporting = false
                }
            }
            .alert(
                importMessage ?? "",
                isPresented: Binding(
                    get: { importMessage != nil },
                    set: { isShown in
                        if !isShown {
                            importMessage = nil
                        }
                    }
                )
            ) {
                Button("好") {}
            }
            // K1：有人要開錄，先切到錄音頁；面板由首頁打開。正在錄、錄音面板還開著（可能在編輯頁上）就不動。
            .onChange(of: RecordingLauncher.shared.request) { _, _ in showHomeIfRequested() }
            .onChange(of: RecordingLauncher.shared.hasOpenPanel) { _, _ in showHomeIfRequested() }
            // 面板剛升起、還沒錄到時又按一次：那次的意思已經做到了，不要等錄完又開一段。
            .onChange(of: recorder.isRecording) { _, isRecording in
                if isRecording {
                    RecordingLauncher.shared.forgetRequest()
                }
            }
    }

    /// 錄音優先：正在錄、錄音面板開著、有人剛要開錄都先不跳更新提示。看文字稿時也不打斷，回到錄音頁才跳。
    /// 分享音檔進來也讓路，不然匯入結果那句會被新功能頁擋住。
    private var canShowUpdateNotice: Bool {
        let launcher = RecordingLauncher.shared
        let isRecordingBusy = recorder.isRecording || isRecordingShown
            || launcher.hasOpenPanel || launcher.request != nil
        let isImportBusy = isImporting || importMessage != nil
        return !isRecordingBusy && !isImportBusy && page != .transcripts
    }

    private var pages: some View {
        TabView(selection: Binding(get: { page }, set: select)) {
            Tab("文字稿", systemImage: "doc.text", value: RootPage.transcripts) {
                transcriptsStack
            }
            Tab("錄音", systemImage: "mic", value: RootPage.home) {
                homeStack
            }
            Tab("設定", systemImage: "gearshape", value: RootPage.settings) {
                settingsStack
            }
        }
        .tint(Token.Colors.link)
    }

    private var homeStack: some View {
        NavigationStack {
            HomeView(
                arrivedFrom: $arrivedFrom,
                isRecordingShown: $isRecordingShown,
                isPendingShown: $isPendingShown,
                onOpenTranscript: open,
                onOpenSettings: openKeySettings,
                onShowHome: showHome
            )
            // 2026-12-10 成就：錄音頁頂上的解鎖提示，點了先進設定再進成就頁（返回會回到設定）。
            .achievementToast { openSettings([.achievements]) }
        }
    }

    private var settingsStack: some View {
        NavigationStack(path: $settingsPath) {
            SettingsView(onOpenAchievements: { settingsPath.append(.achievements) })
                // U3a：「去設定金鑰」一次到金鑰頁，目的地要登記在最外層才接得到。
                .navigationDestination(for: SettingsView.Route.self) { route in
                    switch route {
                    case .apiKey:
                        APIKeySettingsView()
                    case .achievements:
                        AchievementsView()
                    case .plus:
                        PlusStatusView()
                    }
                }
        }
        .id(settingsStackID)
    }

    private var transcriptsStack: some View {
        NavigationStack {
            TranscriptListView(opening: openingTranscript, onOpenHome: showHome)
        }
        .id(transcriptsStackID)
    }

    private func showHomeIfRequested() {
        if RecordingLauncher.shared.canStart(isRecording: recorder.isRecording) {
            showHome()
        }
    }

    /// 讀不到、刪不掉就留著，下次回到前景再清；診斷紀錄只記篇數。
    private func deleteExpiredTrash() {
        do {
            let deletedIDs = try TranscriptStore().deleteExpiredTrash()
            guard !deletedIDs.isEmpty else {
                return
            }
            RetainedRecordings().remove(for: deletedIDs, excluding: queue.inFlight)
            DiagnosticLog.shared.record("垃圾桶清掉 \(deletedIDs.count) 篇")
        } catch {
            DiagnosticLog.shared.record("垃圾桶沒清成：\(type(of: error))")
        }
    }

    private func openFromNotification(_ id: UUID?) {
        guard let id else {
            return
        }
        NotificationRouter.shared.openTranscriptID = nil
        // 編輯頁上也能錄（Y4）：換篇會把那頁連錄音面板一起拆掉，錄音中就不換，錄完自己點開。
        guard !recorder.isRecording else {
            return
        }
        // 那篇讀不到（剛好被刪了）就停在原本那頁，什麼都不做。
        let transcripts = (try? TranscriptStore().loadAll().transcripts) ?? []
        guard let transcript = transcripts.first(where: { $0.id == id }) else {
            return
        }
        open(transcript)
    }
}

/// 換到哪一頁、要不要順便推進去。
private extension RootView {
    /// 點分頁列和程式自己換頁都走這裡。
    func select(_ target: RootPage) {
        guard target != page else {
            return
        }
        if target == .home {
            arrivedFrom = page
        }
        page = target
    }

    /// 錄音頁的金鑰卡、沒金鑰結局的「去設定金鑰」、金鑰錯誤結局的「去設定」都走這裡（改版第 3 項）：
    /// 換到設定、直接打開金鑰頁，返回一次就是設定第一層。
    /// 走芋音伺服器時沒有金鑰頁，停在設定第一層。
    func openKeySettings() {
        openSettings(PlusStore.shared.route == .ownKey ? [.apiKey] : [])
    }

    /// 點了到期通知。文字稿那邊開著的面板會蓋住整個螢幕，先整疊收掉；手上的字收掉前會存好。
    func openPlusStatus() {
        if page == .transcripts {
            rebuildTranscripts(opening: nil)
        }
        openSettings(PlusStore.shared.subscription == nil ? [] : [.plus])
    }

    func openSettings(_ route: [SettingsView.Route]) {
        isPendingShown = false
        rebuildSettings(route)
        select(.settings)
    }

    /// 錄音面板「打開這篇」、點通知：換到文字稿，再推那一篇。
    func open(_ transcript: Transcript) {
        isPendingShown = false
        closeSettingsIfShown()
        rebuildTranscripts(opening: transcript)
        select(.transcripts)
    }

    /// 要開錄、分享音檔進來時回到錄音頁，推進去的頁一起收掉。
    /// 文字稿那邊開著的稿子也收掉：留著的話，之後在設定清除所有資料，切回來還看得到那篇的字。
    func showHome() {
        isPendingShown = false
        if page == .transcripts {
            rebuildTranscripts(opening: nil)
        }
        closeSettingsIfShown()
        select(.home)
    }

    /// 設定開著的大貼紙、寫信畫面會蓋住整個螢幕，換走時整疊重建一起收掉，不然錄音畫面被它擋住。
    func closeSettingsIfShown() {
        if page == .settings {
            rebuildSettings([])
        }
    }

    func rebuildSettings(_ route: [SettingsView.Route]) {
        settingsStackID = UUID()
        settingsPath = route
    }

    /// 開著的稿子會跟著收掉，先請它把手上的字存好。
    func rebuildTranscripts(opening transcript: Transcript?) {
        queue.saveOpenEditors()
        openingTranscript = transcript
        transcriptsStackID = UUID()
    }
}
