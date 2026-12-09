import SwiftUI

/// 三個分頁：左「文字稿」、中「錄音」、右「設定」，打開停在中間。每個分頁有自己的 NavigationStack。
/// 2026-11-02 米選左右滑＋頁面小點；2026-11-08 米改成原生底部分頁列（iOS 26 是浮在底部的玻璃列）。
/// 左右滑的結構讓系統大標貼左緣、錄音鈕置中不準、大標上面空一塊，換成系統分頁列這三個一起沒了。
/// 2026-11-26 改過自畫懸浮膠囊，2026-11-27 米說改回 iOS 原生分頁列。
struct RootTabView: View {
    enum Page: Hashable {
        case transcripts
        case home
        case settings
    }

    @State private var page = Page.home
    /// 錄音面板「打開這篇」要推的那一篇。換一篇就重建清單頁（`.id`），讓它照 `opening` 推進去。
    @State private var openingTranscript: Transcript?
    /// 設定分頁推到哪。U3a：「去設定金鑰」那幾顆直接放金鑰頁進來，返回就是設定第一層。
    @State private var settingsPath: [SettingsView.Route] = []
    /// 換一個就整個設定分頁重建：原本停在進階、詞彙這些子頁的也清掉，才不會疊在金鑰頁上面。
    @State private var settingsStackID = UUID()
    @Environment(TranscriptionQueue.self) private var queue
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Recorder.self) private var recorder
    /// K7：從語音備忘錄分享進來之後要講的那句。
    @State private var importMessage: String?

    var body: some View {
        TabView(selection: $page) {
            NavigationStack {
                TranscriptListView(opening: openingTranscript, onOpenHome: { page = .home })
                    .id(openingTranscript?.id)
            }
            .tabItem { Label("文字稿", systemImage: "doc.text") }
            .tag(Page.transcripts)

            NavigationStack {
                HomeView(
                    isCurrentPage: page == .home,
                    onOpenTranscript: open,
                    onOpenSettings: openKeySettings,
                    onShowHome: { page = .home }
                )
            }
            .tabItem { Label("錄音", systemImage: "mic") }
            .tag(Page.home)

            NavigationStack(path: $settingsPath) {
                SettingsView()
            }
            .id(settingsStackID)
            .tabItem { Label("設定", systemImage: "gearshape") }
            .tag(Page.settings)
        }
        .tint(Token.Colors.link)
        // S4-3：點了「文字稿好了」通知。冷啟動時 id 在畫面出來前就到了，onChange 看不到，要 onAppear 補。
        .onAppear { openFromNotification(NotificationRouter.shared.openTranscriptID) }
        // 2026-11-24：打開、回到前景時清一次過期的垃圾桶，再看要不要自動備份。
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                deleteExpiredTrash()
                Task { await AutoBackup.shared.runIfDue() }
            }
        }
        .onChange(of: NotificationRouter.shared.openTranscriptID) { _, id in
            openFromNotification(id)
        }
        // K7：語音備忘錄、檔案 App 用「分享 → 米說」送進來的音檔。收進待轉錄，切到錄音頁看得到那一列。
        .onOpenURL { url in
            page = .home
            Task { importMessage = await ImportAudioButton.importAndStart(url, queue: queue) }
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

    private func showHomeIfRequested() {
        if RecordingLauncher.shared.canStart(isRecording: recorder.isRecording) {
            page = .home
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
        // 那篇讀不到（剛好被刪了）就停在原本的分頁，什麼都不做。
        let transcripts = (try? TranscriptStore().loadAll().transcripts) ?? []
        guard let transcript = transcripts.first(where: { $0.id == id }) else {
            return
        }
        open(transcript)
    }

    /// 錄音分頁的金鑰卡、沒金鑰結局的「去設定金鑰」、金鑰錯誤結局的「去設定」都走這裡（改版第 3 項）。
    private func openKeySettings() {
        settingsStackID = UUID()
        settingsPath = [.apiKey]
        page = .settings
    }

    private func open(_ transcript: Transcript) {
        openingTranscript = transcript
        page = .transcripts
    }
}
