import SwiftUI

/// 「文字稿」推入頁（片 D7、E3 復原、E6 搜尋）：歷史篇最新在上，點一列開詳情。
/// 讀不到的篇數照 PRD 說「原檔已保留」，不自己清空。
/// 片 D6「打開這篇」從錄音面板進來時先推到那一篇；返回落在清單，刪除照樣走「已刪除・復原」。
/// 2026-11-07 統一風格：分「今天／本週／更早」、列是日期在上兩行預覽、空清單有玉米、狀態條統一。
/// 2026-11-14 照 domy-design：列本來就是 domy 的 ListRow（日期在上、內容兩行），顏色與圓角跟著代號換。
/// W6：照標籤篩、選幾篇合併成一篇，在 `TranscriptListView+Organize.swift`。
/// 2026-11-24：照最後改的時間排、分草稿與已發布（`+Filter`）；刪掉的進垃圾桶（`+Deletion`）。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 弧頂在搜尋列下面，列放在淡紫上；一篇都沒有時整頁換成 `TranscriptListEmptyPage`。
/// 2026-11-26 米（QC-0014）嫌擠，選設計稿 A「清爽列表」：不放卡片和箭頭、日期縮短放右邊、一列兩行。
struct TranscriptListView: View {
    static let todayTitle = "今天"
    static let weekTitle = "本週"
    static let olderTitle = "更早"
    static let loadFailedNote = "文字稿一時讀不到，檔案都還在。這裡是上次讀到的。"

    static let rowInsets = EdgeInsets(
        top: Token.Space.m, leading: .zero, bottom: Token.Space.m, trailing: .zero
    )
    static let headerInsets = EdgeInsets(
        top: Token.Space.l, leading: .zero, bottom: Token.Space.xs, trailing: .zero
    )

    /// 「已刪除・復原」留多久（PRD：5 秒內可復原）。
    static let undoWindowSeconds: Double = 5
    /// 「芋音學會了…」停多久：詞要讀得完，比「已複製」的 2 秒長一點。
    static let learnedNoteSeconds: Double = 4

    private let openingTranscript: Transcript?
    private let onOpenHome: () -> Void
    @Environment(TranscriptionQueue.self) var queue
    @State var openedTranscript: Transcript?
    @State private var hasOpenedInitialTranscript = false
    @State var transcripts: [Transcript] = []
    @State var unreadableCount = 0
    @State private var loadFailed = false
    /// 讀過了才知道是不是真的一篇都沒有，不然剛打開會先閃一下空的那頁。
    @State private var hasLoaded = false
    @State var deleteFailed = false
    @State var query = ""
    /// 真的拿去搜的字：停手 `searchDelayMilliseconds` 才跟上 `query`，清空時馬上跟上（性能檢查 H3）。
    @State var searchKeyword = ""
    @State var pendingDeletion: Transcript?
    @State var deletionTask: Task<Void, Never>?
    @State var deleteCount = 0
    /// 2026-11-24：只看草稿或已發布；nil 是全部。
    @State var publishFilter: PublishFilter?
    @State var publishFailed = false
    /// 2026-11-24：垃圾桶裡有幾篇、垃圾桶那頁開著沒。
    @State var trashCount = 0
    @State var droppedRecordingCount = 0
    @State var showsTrash = false
    /// W6：只看這個標籤的篇；nil 是全部。
    @State var selectedTag: String?
    /// W6：選取模式，點列是勾起來，不是打開。
    @State var isSelecting = false
    @State var selectedIDs: Set<UUID> = []
    @State var mergeFailed = false
    /// 2026-11-15：新文稿存不進去。
    @State var newDraftFailed = false
    /// 右上「匯入音檔」按了沒（選檔畫面掛在這頁上）。
    @State var isImportingAudio = false
    /// 2026-12-09：剛自動加進詞彙的詞，底下講一聲就收（`+Deletion` 的 `noteLearned`）。
    @State var learnedNote: String?

    init(opening transcript: Transcript?, onOpenHome: @escaping () -> Void) {
        openingTranscript = transcript
        self.onOpenHome = onOpenHome
    }

    var body: some View {
        // 篩選＋全文搜尋只算一次，分組、空狀態、垃圾桶那列共用；之前一次重畫要搜到五次（性能檢查 H3）。
        let visible = visibleTranscripts
        // 外面這層一直在：清單和空的那頁互換時，讀檔、推進去的頁、復原條都不會重來。
        ZStack {
            if isBlank(visible) {
                TranscriptListEmptyPage(
                    trashTitle: hasTrash ? trashTitle : nil,
                    onOpenHome: onOpenHome,
                    onOpenTrash: openTrash
                )
            } else {
                list(of: visible)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if isSelecting {
                mergeBar
            } else {
                undoBanner
            }
        }
        .sensoryFeedbackIfEnabled(Token.Haptics.deleted, trigger: deleteCount)
        .navigationTitle(pageTitle)
        // 2026-12-10 米：「標題文字拿掉」：不出大標，導覽列上一行小字跟返回鈕在一起。
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // 2026-12-16 米：「維持原樣右上三顆」。
            ToolbarItem(placement: .topBarTrailing) { newDraftButton }
            ToolbarItem(placement: .topBarTrailing) {
                Button("匯入音檔", systemImage: "square.and.arrow.down") {
                    isImportingAudio = true
                }
            }
            organizeToolbar
        }
        .modifier(ImportAudioImporter(isPresented: $isImportingAudio))
        .navigationDestination(item: $openedTranscript) { detail(of: $0) }
        .navigationDestination(isPresented: $showsTrash) { TrashView(onChange: reload) }
        .task {
            // 從詳情頁返回時那頁還沒收尾，先請它把字存好再讀。
            queue.saveOpenEditors()
            reload()
            openInitialTranscriptOnce()
        }
        .task(id: query) { await settleSearchKeyword() }
        // 底下換成合併鈕時，分頁列讓開。
        .toolbarVisibility(isSelecting ? .hidden : .automatic, for: .tabBar)
        .onDisappear {
            commitDeletionNow()
            stopSelecting()
        }
        .onChange(of: AppSettings.shared.autoAddedVocabulary) { old, new in
            noteLearned(new.filter { !old.contains($0) })
        }
        .alert("新文稿沒開成，再按一次。", isPresented: $newDraftFailed) {
            Button("好") {}
        }
        .alert("沒改成，這篇還是原來的樣子。", isPresented: $publishFailed) {
            Button("好") {}
        }
    }

    private func list(of visible: [Transcript]) -> some View {
        List {
            // 矮矮一塊，弧頂剛好在搜尋列下面。
            HorizonSkySection(gap: Token.Space.s) {
                Color.clear.frame(height: .zero)
            }
            if let bannerText {
                unreadableBanner(bannerText)
            }
            ForEach(Self.groups(of: visible), id: \.title) { group in
                Section {
                    ForEach(group.transcripts) { transcript in
                        if isSelecting {
                            selectableRow(transcript, group: group.title)
                        } else {
                            openableRow(transcript, group: group.title)
                                // 2026-12-22 換頁改回分頁列，左滑放回來；長按也留著。
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    publishButton(transcript).tint(Token.Colors.link)
                                }
                                .contextMenu { publishButton(transcript) }
                        }
                    }
                    // 設計稿 A：列不放白卡，直接在底色上，左右貼齊大標題，中間一條細線。
                    .listRowBackground(Color.clear)
                    .listRowInsets(Self.rowInsets)
                    .listRowSeparatorTint(Token.Horizon.track)
                } header: {
                    Text(group.title)
                        .font(Token.Fonts.footnote)
                        .fontWeight(.semibold)
                        .foregroundStyle(Token.Horizon.groundSecondary)
                        .textCase(nil)
                        .listRowInsets(Self.headerInsets)
                }
            }
            trashRow(hasVisible: !visible.isEmpty)
        }
        .horizonPage()
        // 不寫明的話 iOS 26 會把搜尋列放到底部。
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "搜尋文字稿"
        )
        .overlay { emptyOverlay(isEmpty: visible.isEmpty) }
    }

    private func detail(of transcript: Transcript) -> some View {
        // 返回時清單的 `.task` 比這頁收尾早（空白的還沒丟、補錄還沒接），離開後要再補讀；只讀那一篇，不多讀一次全部（性能檢查 H2）。
        TranscriptDetailView(
            transcript: transcript,
            onDelete: softDelete,
            onLeave: refresh(afterLeaving:)
        )
    }

    /// `.task` 每次回到這頁都會跑，所以要記住已經推過，不然從詳情返回又被推回去。
    private func openInitialTranscriptOnce() {
        guard !hasOpenedInitialTranscript, let openingTranscript else {
            return
        }
        hasOpenedInitialTranscript = true
        openedTranscript = openingTranscript
    }

    /// 壞掉另存的與一時讀不到的都算，兩種的原檔都沒刪。
    static func unreadableNote(_ count: Int) -> String {
        "有 \(count) 篇文字稿讀不到，原檔已保留。"
    }

    func reload() {
        do {
            let result = try TranscriptStore().loadAll()
            transcripts = Self.listOrder(result.transcripts)
            unreadableCount = result.unreadableCount
            loadFailed = false
            hasLoaded = true
            reloadTrashCount()
        } catch {
            loadFailed = true
        }
    }
}

/// 讀不到的橫幅與空狀態。列在 `TranscriptListView+Organize.swift`。
private extension TranscriptListView {
    /// 真的一篇都沒有，不是在搜、在篩，也不是讀不到。
    func isBlank(_ visible: [Transcript]) -> Bool {
        visible.isEmpty && hasLoaded && !loadFailed && unreadableCount == 0
            && query.isEmpty && searchKeyword.isEmpty && !isFiltering
    }

    /// 整頁空的時候讀取失敗由空狀態講，不講兩次。
    var bannerText: String? {
        if loadFailed, !transcripts.isEmpty || unreadableCount > 0 {
            return Self.loadFailedNote
        }
        return unreadableCount > 0 && !loadFailed ? Self.unreadableNote(unreadableCount) : nil
    }

    func unreadableBanner(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(Token.Colors.danger)
                .accessibilityHidden(true)
            Text(text)
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.textPrimary)
        }
        .listRowBackground(Token.Colors.rowBackground)
    }

    @ViewBuilder
    func emptyOverlay(isEmpty: Bool) -> some View {
        // 跟清單同一個字：打字中還沒搜的那 0.3 秒，不先講「沒有找到」。
        let keyword = searchKeyword
        // 2026-11-08 米選原生：空狀態都用系統的 ContentUnavailableView（圖示、標題、說明、按鈕）。
        // 2026-11-14 照 domy 的 EmptyState：下一步那顆是小的主要按鈕（這頁沒有別的主要按鈕）。
        // 不用系統內建的搜尋空狀態：它的字跟著 App 語系走，可能跑出英文。
        if isEmpty, !keyword.isEmpty {
            ContentUnavailableView {
                Label("沒有找到", systemImage: "magnifyingglass")
            } description: {
                Text("沒有包含『\(keyword)』的文字稿")
            } actions: {
                Button("清除搜尋") {
                    query = ""
                }
                .buttonStyle(PrimaryButtonStyle(isCompact: true))
            }
        } else if isEmpty, let selectedTag {
            ContentUnavailableView {
                Label("沒有這個標籤的文字稿", systemImage: "tag")
            } description: {
                Text("「\(selectedTag)」這個標籤現在沒有掛在任何一篇上。")
            } actions: {
                showAllButton
            }
        } else if isEmpty, let publishFilter {
            ContentUnavailableView {
                Label(publishFilter.emptyTitle, systemImage: publishFilter.emptyImage)
            } description: {
                Text(publishFilter.emptyNote)
            } actions: {
                showAllButton
            }
        } else if isEmpty, loadFailed, unreadableCount == 0 {
            ContentUnavailableView {
                Label("文字稿一時讀不到", systemImage: "exclamationmark.triangle")
            } description: {
                Text("檔案都還在，等一下再打開這頁。")
            }
        }
    }

    var showAllButton: some View {
        Button("看全部") {
            selectedTag = nil
            publishFilter = nil
        }
        .buttonStyle(PrimaryButtonStyle(isCompact: true))
    }
}
