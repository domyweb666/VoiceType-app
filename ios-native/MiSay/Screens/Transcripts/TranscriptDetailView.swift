import SwiftUI

/// 文字稿詳情（片 E1～E5）。2026-11-08 米：米說是讓人錄很長、再簡單修飾的，這頁改成備忘錄式編輯器。
/// 整頁白紙就是正文。2026-12-10 米：「文字頁面真的得大改」「不夠簡潔」：頂上只留返回和「⋯」，
/// 常用的四件事（複製、匯出、AI 改寫、接著錄）搬到底下自製的動作列（`TranscriptActionBar`）；
/// 打字時動作列收掉，右上換成完成的勾。2026-12-15 米選 V2：改寫那顆改叫「AI」，開面板（`TranscriptAIPanel`）。
/// 口語稿與錄音收進「⋯ → 錄音與原稿」，從下面升起一張唯讀的頁。改字停下來 1 秒就存（E2）；刪除走「⋯」（E3）。
/// 重新潤飾拿掉了（會把改好的字整篇蓋掉）；只剩還沒有文字稿的那篇有「整理這篇」。
/// 改字、整理、複製那些動作在 `TranscriptDetailView+Editing.swift`，所以狀態不加 private。
/// 2026-11-24 Y4：正文上面有標題；錄音面板直接升在這頁上。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：底換成米白，
/// 底下動作列放在弧線下面的淡紫上，弧線就是字數目標走到哪；打字時整塊收掉，字數搬到頂上中間。
struct TranscriptDetailView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(TranscriptionQueue.self) var queue
    @Environment(Recorder.self) var recorder
    @State var transcript: Transcript
    @State var draftEdit: String
    /// Y6：錄音與原稿那張頁（口語稿、AI 改了什麼、聽原音、重新轉錄）。
    @State var showsSource = false
    @State var autosaveTask: Task<Void, Never>?
    @State var polishTask: Task<Void, Never>?
    @State var isPolishing = false
    @State var polishFailed = false
    /// 2026-12-09：用更強的潤飾再整理一次（`+Repolish`）：確認框開著沒、沒成功時要講的那句。
    @State var isConfirmingRepolish = false
    @State var repolishFailure: String?
    /// 免費額度用完才沒做的，那個框多一顆「看方案」。
    @State var repolishOffersPlans = false
    /// 2026-12-20：要用 AI 但還沒同意時記著要做什麼；錄音與原稿那張頁收好之後要不要重新轉錄。
    @State var consentRequest: AIConsentRequest?
    @State var retranscribesAfterSource = false
    @State var isConfirmingDelete = false
    /// Y1：匯出那張頁。
    @State var showsExport = false
    /// W1：改寫成其他格式那張頁、正在改寫哪一種、改寫沒成功那句話。
    @State var showsRewrites = false
    @State var rewritingKind: RewriteKind?
    @State var rewriteTask: Task<Void, Never>?
    @State var rewriteFailure: String?
    /// 2026-12-15 V2：底下「AI」那張面板，與在面板上點了哪一項（面板收好才做）。
    @State var showsAIPanel = false
    @State var aiPanelChoice: TranscriptAIPanel.Choice?
    /// 在面板上按了要 Plus 的，面板收好才開付費頁。
    @State var plusRequest: PlusDeskRequest?
    /// Y5：改寫好的那幾篇、要開哪一篇、逐篇複製那張頁。
    @State var derived = DerivedPages()
    /// 2026-12-20：「這篇一路長大」那張頁（`+Growth`）。
    @State var showsGrowth = false
    /// 2026-12-20：補錄卡進去、這次的小結、字數目標、上次停在這裡（`+Manuscript`）。
    @State var feel = ManuscriptFeel()
    /// 請 AI 看整篇那張頁，與這次打開問到的意見（離開這頁就不留）。
    @State var showsReview = false
    @State var review = ReviewSheet.Session()
    /// 「這趟講了幾件事」那張頁，與這次打開分到的結果（`+Split`）。
    @State var showsSplit = false
    @State var split = SplitSheet.Session()
    /// W6：編這篇標籤的那張頁。
    @State var showsTags = false
    /// 打開標籤頁那一下讀的舊標籤；放在頁的內容裡算的話，頁每重畫一次就讀一次全部文字稿（性能檢查 H2）。
    @State var knownTags: [String] = []
    /// 底下那行一下就收的一句話。
    @State var note: String?
    @State var copyCount = 0
    @State var showsCopied = false
    @State var saveFailed = false
    /// 2026-11-15 寫長文：大綱與尋找那張頁、要跳到第幾個字。
    @State var showsOutline = false
    @State var jumpTarget: Range<Int>?
    /// Y6：打開時是一篇空白新文稿，離開時還是空的就不留；這頁自己收掉了沒（`+Leaving`）。
    @State var openedBlank: Bool
    @State var wasDiscarded = false
    /// 打開這頁時是第幾次刪光之後（`TranscriptStore+Erase`）：中間刪過全部資料，這頁的字就不存回去。
    @State var openedEraseGeneration: Int
    /// 版本紀錄那張頁；下次該留版的時間（nil 是這次打開還沒留過）。
    @State var showsVersions = false
    @State var versionDueAt: Date?
    /// 用哪一種編輯框：打開這頁時讀一次，開著這頁不中途換。
    @State var usesPlainEditor = AppSettings.shared.usesPlainEditor
    /// 鍵盤是不是升著，一種編輯框一份：系統的看焦點，新的自己回報。要讀要寫都走 `isEditing`。
    @State var isPlainEditing = false
    @State var editorHandle = PlainTextHandle()
    /// Y4 標題（`+Title`）、在這頁錄音（`+RecordHere`）。
    @State var titleEdit: String
    @State var titleTask: Task<Void, Never>?
    @State var titleSaveFailed = false
    @FocusState var isTitleFocused: Bool
    @State var showsRecorder = false
    @State var recordInsertion: InsertionPoint?
    /// 2026-12-25 錄完先問：面板從哪一步開始、剛才那段沒留下來整理的話是丟掉還是先放著（`+RecordHere`）。
    @State var recorderStart = RecordingSheetView.Start.record
    @State var recordingSetAside: RecordingSheetView.SetAside?
    @State var editorToken = UUID()
    @FocusState var isSystemEditorFocused: Bool

    /// Y5：從哪一篇點進來的（改寫稿與原篇互相開）；清單開的是 nil。
    let openedFrom: UUID?
    /// 刪除交給清單處理（它要顯示「已刪除・復原」）。
    let onDelete: (Transcript) -> Void
    /// 離開這頁、該存該丟的都做完之後叫一次。清單靠它重讀：它自己回到畫面時讀的那次比這裡早，
    /// 空白新文稿還沒丟、最後幾個字還沒存（2026-11-16 模擬器上看到空白那篇留在清單）。給的是離開的那篇。
    let onLeave: (UUID) -> Void

    /// 秒數照設計檔「草稿每次停止打字 1 秒就存」。
    static let autosaveDelaySeconds: Double = 1

    /// 「潤飾：保留原聲・gpt-5.4-mini」；以前的篇沒記潤飾方式，照舊「潤飾模型：x」。
    static func polishNote(model: String, style: String?) -> String {
        guard let title = PolishStyle.title(forStored: style) else {
            return "潤飾模型：\(model)"
        }
        return "潤飾：\(title)・\(model)"
    }

    init(
        transcript: Transcript,
        openedFrom: UUID? = nil,
        onDelete: @escaping (Transcript) -> Void,
        onLeave: @escaping (UUID) -> Void = { _ in }
    ) {
        _transcript = State(initialValue: transcript)
        _draftEdit = State(initialValue: transcript.draftText ?? "")
        _openedBlank = State(initialValue: transcript.isBlankDraft)
        _openedEraseGeneration = State(initialValue: TranscriptStore.eraseGeneration)
        _titleEdit = State(initialValue: transcript.title ?? "")
        self.openedFrom = openedFrom
        self.onDelete = onDelete
        self.onLeave = onLeave
    }

    var body: some View {
        withHedges(withGrowth(withRepolish(withSplit(withRecording(withManuscript(page))))))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Token.Colors.groupedBackground)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            // 底下有自己的動作列和鍵盤，分頁列讓開。
            .toolbarVisibility(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom) { bottomLine }
            .sheet(isPresented: $showsSource, onDismiss: sourceClosed) { sourceSheet }
            .sheet(isPresented: $showsAIPanel, onDismiss: runAIPanelChoice) { aiPanel }
            .sheet(isPresented: $showsRewrites, onDismiss: openPendingRelated) { rewritesSheet }
            .sheet(isPresented: $derived.showsThreadsParts) { threadsPartsSheet }
            .navigationDestination(isPresented: $derived.showsOpened) { relatedPage }
            .sheet(isPresented: $showsReview) { reviewSheet }
            .sheet(isPresented: $showsTags) { tagsSheet }
            .sheet(isPresented: $showsOutline) { outlineSheet }
            .sheet(isPresented: $showsVersions) { versionsSheet }
            .sheet(isPresented: $showsExport) { exportSheet }
            .confirmationDialog(
                "刪掉這篇？",
                isPresented: $isConfirmingDelete,
                titleVisibility: .visible
            ) {
                Button("刪除這篇文字稿", role: .destructive) {
                    flushAutosave()
                    onDelete(transcript)
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
            .sensoryFeedbackIfEnabled(Token.Haptics.copied, trigger: copyCount)
            .onChange(of: draftEdit) { _, _ in scheduleAutosave() }
            .onAppear(perform: pageAppeared)
            .onDisappear {
                // 離開這頁就停：再打開這篇是另一份畫面，改寫完存回來會跟它互相蓋。
                cancelRewrite()
                cancelReview()
                cancelSplit()
                leaveEditor()
                discardIfBlank()
                // 這次改對的詞加進自訂詞彙（開關關著就不跑）。
                // 只看這一篇，不為了一篇把全部文字稿讀一次（性能檢查 H2）。
                CorrectedWordsRunner.start(only: transcript.id)
                onLeave(transcript.id)
            }
    }

    /// 複製、匯出用的那份：有文字稿就是編輯框裡的字，沒有就是口語稿。
    var currentText: String {
        transcript.draftText == nil ? transcript.rawText : draftEdit
    }
}

/// 畫面的各塊：正文、頂上一排、底下一行。錄音與原稿那張頁在 `SourceSheet`。
private extension TranscriptDetailView {
    var page: some View {
        VStack(alignment: .leading, spacing: Token.Space.xs) {
            titleField
            if transcript.draftText == nil {
                unpolishedPage
            } else {
                editor
            }
        }
    }

    /// 日期放在頂上中間，不佔正文的地方（備忘錄也是這樣）。打字時換成字數（寫長文要看進度），點了設目標。
    @ViewBuilder
    var dateTitle: some View {
        if isTyping {
            if showsGoalBar {
                goalBar
            } else {
                progressMenu
            }
        } else {
            Text(TranscriptListView.subtitle(for: transcript))
                .font(Token.Fonts.footnote)
                .foregroundStyle(Token.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    @ToolbarContentBuilder
    var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) { dateTitle }
        ToolbarItem(placement: .topBarTrailing) {
            if isTyping {
                doneButton
            } else {
                moreMenu
            }
        }
    }

    /// 打字時才出現，按了收鍵盤（字早就自動存了）。深紫底，紅色留給底下「AI」那顆。
    var doneButton: some View {
        Button {
            isEditing = false
            isTitleFocused = false
        } label: {
            Image(systemName: "checkmark")
                .fontWeight(.semibold)
                .foregroundStyle(Token.Colors.onAccent)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .tint(Token.Horizon.line)
        .accessibilityLabel("完成")
    }

    /// 底下：有狀態就先講狀態（一次一件），排在弧線上面，打字時照樣看得到；不打字時再加弧線那塊。
    var bottomLine: some View {
        VStack(spacing: .zero) {
            statusStrip
            if !isTyping {
                shelf
                    .horizonShelf(progress: goalProgress?.fraction)
            }
        }
        .stripSlides(on: statusKind)
    }

    /// 弧線下面淡紫那塊：字數目標、改寫卡、動作列。
    var shelf: some View {
        VStack(spacing: .zero) {
            goalBar
            rewriteCards
            TranscriptActionBar(
                hasText: !currentText.isEmpty,
                canUseAI: aiPanel.hasEnabledItem,
                canRecord: !isLocked,
                onCopy: copy,
                onExport: openExport,
                onAI: openAIPanel,
                onRecord: appendRecording
            )
        }
        // 沒有字數那行時，最上面換成靠左的字與圖示；弧線左右兩端比中間低，再往下讓一點才不會壓到。
        .padding(.top, showsGoalBar ? .zero : Token.Space.s)
        .padding(.bottom, Token.Space.s)
    }
}
