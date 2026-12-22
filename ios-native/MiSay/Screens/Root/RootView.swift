import SwiftUI

/// 2026-12-10 米：「或許不需要底層選單」：底部三個分頁拿掉。錄音當首頁（`HomeView`），
/// 文字稿和設定改成首頁頂上的兩顆鈕，按了推進去，返回就回錄音。整個 App 一個 NavigationStack。
/// 以前（2026-11-02 左右滑、11-08 起原生底部分頁列）的經過見 git 紀錄。
/// 2026-12-16 米選做法一（`.vibe/換頁方向方案-2026-12-16.md`）：左到右是文字稿｜錄音｜設定，
/// 文字稿不再推進來（推頁一律從右邊來），改成從左邊蓋上一層，這層自己帶一疊頁面。
/// 2026-12-21 米：「想改成左右滑換頁」：三頁排成一橫排，手指滑和按鈕都能換（`RootView+Paging`），
/// 設定也改成自己一疊。只有每頁的最外層能滑，推進去的頁往右滑是回上一頁。
struct RootView: View {
    /// 錄音頁推進去的頁（待轉錄）。
    @State private var path = NavigationPath()
    @State var settingsPath: [SettingsView.Route] = []
    @State var page = RootPage.home
    /// 現在放著的旁邊那頁（文字稿、設定）：看得到或正在滑才放。
    @State var sidePages: Set<RootPage> = []
    /// 停在最外層的頁，推了別頁進去的不在裡面。
    @State var rootPages: Set<ShownRootPage> = []
    @State var dragStep: Int?
    @State var dragOffset: CGFloat = .zero
    @State var pageWidth: CGFloat = .zero
    @State var isSelectingTranscripts = false
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    /// 錄音面板「打開這篇」要推的那一篇。換一篇就重建清單頁（`.id`），讓它照 `opening` 推進去。
    @State var openingTranscript: Transcript?
    @Environment(TranscriptionQueue.self) private var queue
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Recorder.self) var recorder
    /// K7：從語音備忘錄分享進來之後要講的那句。
    @State private var importMessage: String?
    @State private var isImporting = false
    /// 首頁正換成錄音那一套。放這層是因為開錄那一刻錄音面板還沒報到，更新提示要先知道讓路。
    @State var isRecordingShown = false

    var body: some View {
        pages
            .updateNotice(
                .misay,
                style: .misay,
                canPresent: canShowUpdateNotice,
                isAtHome: page == .home
            )
            // S4-3：點了「文字稿好了」通知。冷啟動時 id 在畫面出來前就到了，onChange 看不到，要 onAppear 補。
            .onAppear { openFromNotification(NotificationRouter.shared.openTranscriptID) }
            // 2026-11-24：打開、回到前景時清一次過期的垃圾桶，再看要不要自動備份、支援對話有沒有新回覆。
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active {
                    deleteExpiredTrash()
                    Task { await AutoBackup.shared.runIfDue() }
                    Task { await ModelCatalog().refreshIfDue() }
                    Task { await SupportChatSetup.refreshUnread() }
                }
            }
            .onChange(of: NotificationRouter.shared.openTranscriptID) { _, id in
                openFromNotification(id)
            }
            // K7：語音備忘錄、檔案 App 用「分享 → 米說」送進來的音檔。收進待轉錄，回到錄音頁看得到那一列。
            .onOpenURL { url in
                showHome()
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
        ZStack {
            homeStack
                .offset(x: offset(of: .home))
                .accessibilityHidden(page != .home)
            if sidePages.contains(.transcripts) {
                transcriptsStack
                    .offset(x: offset(of: .transcripts))
                    .accessibilityHidden(page != .transcripts)
                    .transition(sideTransition(from: .leading))
                    .zIndex(1)
            }
            if sidePages.contains(.settings) {
                settingsStack
                    .offset(x: offset(of: .settings))
                    .accessibilityHidden(page != .settings)
                    .transition(sideTransition(from: .trailing))
                    .zIndex(1)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            pageWidth = width
        }
        .background {
            PageSwipe(
                canTurn: canTurn,
                onBegan: beginDrag,
                onMoved: drag,
                onEnded: endDrag
            )
        }
    }

    private var homeStack: some View {
        NavigationStack(path: $path) {
            HomeView(
                currentPage: page,
                isRecordingShown: $isRecordingShown,
                onOpenTranscript: open,
                onOpenSettings: openKeySettings,
                onShowHome: showHome,
                onOpenTranscripts: openTranscripts,
                onOpenSettingsPage: { openSettings([]) }
            )
            // 2026-12-10 成就：錄音頁頂上的解鎖提示，點了先進設定再進成就頁（返回會回到設定）。
            .achievementToast { openSettings([.achievements]) }
            .tracksRootPage(.home, in: $rootPages)
        }
        .tint(Token.Colors.link)
    }

    private var settingsStack: some View {
        NavigationStack(path: $settingsPath) {
            SettingsView(
                onOpenHome: showHome,
                onOpenAchievements: { settingsPath.append(.achievements) }
            )
            .tracksRootPage(.settings, in: $rootPages)
            // U3a：「去設定金鑰」一次到金鑰頁，目的地要登記在最外層才接得到。
            .navigationDestination(for: SettingsView.Route.self) { route in
                switch route {
                case .apiKey:
                    APIKeySettingsView()
                case .achievements:
                    AchievementsView()
                }
            }
        }
        .tint(Token.Colors.link)
    }

    /// 文字稿清單。換一篇要打開就整層重建（`.id`），讓清單照 `opening` 推進那一篇。
    private var transcriptsStack: some View {
        NavigationStack {
            TranscriptListView(
                opening: openingTranscript,
                isSelecting: $isSelectingTranscripts,
                onOpenHome: showHome
            )
            .tracksRootPage(.transcripts, in: $rootPages)
        }
        .tint(Token.Colors.link)
        .id(openingTranscript?.id)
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
    /// 錄音頁的金鑰卡、沒金鑰結局的「去設定金鑰」、金鑰錯誤結局的「去設定」都走這裡（改版第 3 項）：
    /// 換到設定、直接打開金鑰頁，返回一次就是設定第一層。
    func openKeySettings() {
        openSettings([.apiKey])
    }

    func openSettings(_ route: [SettingsView.Route]) {
        path = NavigationPath()
        settingsPath = route
        show(.settings)
    }

    /// 首頁頂上的「文字稿」：單純看清單，不帶要打開的那一篇。
    func openTranscripts() {
        openingTranscript = nil
        show(.transcripts)
    }

    /// 錄音面板「打開這篇」、點通知：換到文字稿，再推那一篇。
    func open(_ transcript: Transcript) {
        openingTranscript = transcript
        path = NavigationPath()
        isSelectingTranscripts = false
        show(.transcripts)
    }

    /// 回到錄音頁（推進去的頁一起收掉）。
    func showHome() {
        path = NavigationPath()
        show(.home)
    }
}
