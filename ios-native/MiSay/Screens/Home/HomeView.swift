import SwiftUI

/// 首頁：米 2026-10-31 鎖定的骨架，正中央超大錄音鈕，其他全搬走。
/// 片 A2 的殼；片 C1 把鈕接上錄音面板（方向 D：點一下升起半頁）；片 C6 的待轉錄列在鈕下方，0 個時整列不出現。
/// 片 C4：出現時先把上次被殺掉留下的救回檔撿進待轉錄。
/// 片 D6：出現時、回到前景時自動續轉待轉錄。
/// 2026-11-02 米：左右滑換頁（11/08 改成底部分頁列 `RootTabView`），首頁不再有「文字稿」「⋯」兩顆鈕；面板的「打開這篇」「去設定」交給外層換頁。
/// 2026-12-10 底部分頁列拿掉（`RootView`），文字稿、設定回到頂上兩顆鈕。
/// 2026-11-07 統一風格：錄音鈕改快門式（`RecordButtonLabel`）、提示改「按中間的鈕」、沒金鑰時鈕上方多一張卡。
/// 2026-11-09 米：提示改成長錄音的講法。
/// 2026-11-14 照 domy-design 的錄音畫面：提示第一行升一級、左右邊距 20。
/// 2026-11-24 主力編輯器：上緣那行口述統計拿掉，只留在設定頁。
/// 2026-11-26 米：錄音不彈窗，按下去這頁原地換成錄音中（`RecordingSheetView` 傳 `onClose` 的原地版）；
/// 待機的鈕後面加呼吸光暈（2026-12-15 換快門鈕時拿掉）。
/// 2026-11-27 米選錄音畫面 B 版「上面看、下面按」：待機也照錄音中的排法，上半部大標、灰的 00:00 與平的聲波，
/// 錄音鈕縮小收進底部托盤（`RecordingTrayLayout`）；待轉錄改成大標右邊的膠囊。系統導覽列藏起來，大標自己畫。
/// 2026-12-10 米：「標題文字拿掉」「不需要底層選單」：大標「錄音」拿掉，底部分頁也拿掉，
/// 頂上那行改成左「文字稿」、右「設定」兩顆鈕（待轉錄膠囊照舊在設定左邊）。
/// 2026-12-22 米：「介面還是改為ios原生選單」：兩顆鈕換成底部分頁列，頂上只剩待轉錄膠囊；錄音那一套在畫面上時分頁列收起來。
/// 2026-12-25 米選做法 A：錄完先問要不要留。待機頂上多「還沒決定」膠囊與丟掉後的復原條。待機的內容在 `HomeView+Idle.swift`。
struct HomeView: View {
    /// 剛從哪一頁切回來；剛打開、從待轉錄退回來是 nil。看完就清掉。
    @Binding var arrivedFrom: RootPage?
    /// 這頁現在是錄音那一套（錄音中、整理中、完成…），不是待機的大鈕。
    @Binding var isRecordingShown: Bool
    /// 推進去的是哪張清單。放外層管：有人要開錄時要能把它收掉，不然錄音畫面會被它蓋住。
    @Binding var route: HomeRoute?
    let onOpenTranscript: (Transcript) -> Void
    let onOpenSettings: () -> Void
    /// 有人要開錄，面板要從首頁升起來，先切過來。
    let onShowHome: () -> Void

    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(TranscriptionQueue.self) var queue
    @Environment(Recorder.self) private var recorder
    @State var pendingCount = 0
    /// 2026-12-25 錄完先問：先放著的有幾段、剛丟掉的是哪段（給復原）、復原沒成功。
    @State var undecidedCount = 0
    @State var droppedRecording: PendingRecordings.Recording?
    @State var undoFailed = false
    /// 錄音那一套從哪一步開始；每次打開都換一個身分，不沿用上一次的畫面。
    @State private var recordingStart = RecordingSheetView.Start.record
    @State private var recordingID = UUID()
    @State var hasAPIKey = true
    /// 這次打開 App 跑過第一輪沒。點通知冷啟動會先到文字稿，那次切過來也要跑滿。
    @State private var hasStartedPendingRun = false
    /// 底部被分頁列佔掉多高：現在的、待機時的。
    @State private var bottomInset: CGFloat = .zero
    @State private var idleBottomInset: CGFloat = .zero

    var body: some View {
        ZStack {
            if isRecordingShown {
                RecordingSheetView(
                    queue: queue,
                    recorder: recorder,
                    onOpenTranscript: openFromSheet,
                    onOpenSettings: openSettingsFromSheet,
                    start: recordingStart,
                    onSetAside: noteSetAside,
                    onClose: { [shownID = recordingID] in closeRecording(shownID) }
                )
                .id(recordingID)
                // 分頁列收起來後底下多一截，補回去，停止鈕才會在剛剛按開始的位置。
                .padding(.bottom, max(idleBottomInset - bottomInset, .zero))
                .transition(.opacity)
            } else {
                idleContent
                    .transition(.opacity)
            }
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: Token.Motion.modeSwitch),
            value: isRecordingShown
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.safeAreaInsets.bottom
        } action: { inset in
            bottomInset = inset
            if !isRecordingShown {
                idleBottomInset = inset
            }
        }
        .background(Token.Colors.groupedBackground)
        .toolbarVisibility(isRecordingShown ? .hidden : .automatic, for: .tabBar)
        .navigationDestination(item: $route) { route in
            switch route {
            case .pending:
                PendingListView(onChange: reloadPending)
            case .undecided:
                UndecidedListView(onChange: reloadPending, onKept: showProcessing)
            }
        }
        // 頂上那行是自己畫的膠囊，系統的導覽列只會多空一塊；推進清單時那頁有自己的導覽列。
        .toolbar(.hidden, for: .navigationBar)
        // K1：捷徑、Siri、控制中心丟來的開錄請求（接著錄走文字稿頁自己的面板）。冷啟動時請求在畫面出來前就到了，onAppear 補。
        .onAppear { takeRecordingRequest() }
        .onChange(of: RecordingLauncher.shared.request) { _, _ in takeRecordingRequest() }
        // 留著的請求，等開著的錄音面板（首頁的、文字稿頁的）收掉才開。
        .onChange(of: RecordingLauncher.shared.hasOpenPanel) { _, _ in takeRecordingRequest() }
        // 剛打開、從待轉錄退回來、切分頁回來都會跑。
        .task { refreshOnAppear() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                queue.noteBackgrounded()
            }
            guard phase == .active else {
                return
            }
            reloadKey()
            queue.returnedToForeground()
        }
        .onChange(of: isRecordingShown) { _, shown in
            if !shown {
                reloadPending()
                reloadKey()
                takeRecordingRequest()
            }
        }
        // 匯入的音檔收進來、先在手機上轉完，都會動到它。
        .onChange(of: queue.previews) { _, _ in reloadPending() }
        .onDisappear {
            droppedRecording = nil
            undoFailed = false
        }
        .onChange(of: queue.activity) { _, activity in
            // 背景整理完一筆（或面板收起後才整理完）就重算待轉錄數。
            if activity == .idle {
                reloadPending()
            }
        }
    }

    private func refreshOnAppear() {
        let restartsPendingRun = arrivedFrom?.restartsPendingRunOnReturn ?? true
        arrivedFrom = nil
        reloadKey()
        recoverThenReloadPending()
        guard restartsPendingRun || !hasStartedPendingRun else {
            return
        }
        hasStartedPendingRun = true
        // 從「還沒決定」按整理回來也會跑到這裡，那時整理面板正要打開。
        queue.startPendingRun(isPanelOpening: isRecordingShown)
        CorrectedWordsRunner.start()
    }

    /// 正在錄就不理：一次只錄一段。停在上一段的完成面板時先留著，不收掉使用者正在看的。
    private func takeRecordingRequest() {
        let taken = RecordingLauncher.shared.take(
            isRecording: recorder.isRecording,
            isPanelOpening: isRecordingShown
        )
        guard taken != nil else {
            return
        }
        onShowHome()
        showRecording(.record)
    }

    func showRecording(_ start: RecordingSheetView.Start) {
        droppedRecording = nil
        undoFailed = false
        recordingStart = start
        recordingID = UUID()
        isRecordingShown = true
    }

    /// 收起來的那次整理可能晚一點才跑完、又叫一次關閉：已經換成新的一段就不理它。
    private func closeRecording(_ shownID: UUID) {
        if shownID == recordingID {
            isRecordingShown = false
        }
    }

    /// 「還沒決定的錄音」按了整理：清單收掉，這頁換成整理中。
    private func showProcessing(_ url: URL) {
        route = nil
        showRecording(.process(url))
    }

    /// 先放著的看右上的數字就知道，不另外講；丟掉的要給復原。
    private func noteSetAside(_ setAside: RecordingSheetView.SetAside) {
        droppedRecording = setAside.kind == .dropped ? setAside.recording : nil
    }

    func undoDrop(_ recording: PendingRecordings.Recording) {
        do {
            try queue.restoreDropped(recordingAt: recording.url)
            showRecording(.decide(recording.url))
        } catch {
            droppedRecording = nil
            undoFailed = true
        }
    }

    /// 面板先收起，再請外層換到「文字稿」那頁、推到這一篇。
    private func openFromSheet(_ transcript: Transcript) {
        isRecordingShown = false
        onOpenTranscript(transcript)
    }

    private func openSettingsFromSheet() {
        isRecordingShown = false
        onOpenSettings()
    }

    /// 首頁每次出現（含從別頁返回）都會跑。正在錄的檔也放在救回資料夾裡，
    /// 撿走就會被轉錄、刪掉，後面講的話全沒了，所以錄音中不撿（組塊 S 片 S5）。
    private func recoverThenReloadPending() {
        if !recorder.isRecording {
            // 撿不回來不擋首頁：檔還留在原地，下次再試。
            _ = try? PendingRecordings().recoverAbandonedRecordings()
        }
        reloadPending()
    }

    private func reloadPending() {
        // 讀不到清單時列就不出現；進清單頁會看到讀取失敗的字。
        let shelves = (try? PendingRecordings().shelves()) ?? .init()
        pendingCount = shelves.kept.count
        undecidedCount = shelves.undecided.count
    }

    /// 讀不到 Keychain 就當沒金鑰：卡片多出現一次不傷人，設定頁會講讀取失敗。
    private func reloadKey() {
        let key = (try? APIKeyStore(.claude).read()) ?? ""
        hasAPIKey = !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
