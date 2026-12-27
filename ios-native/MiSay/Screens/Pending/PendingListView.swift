import SwiftUI

/// 待轉錄清單（片 C6）：按了「留下」但還沒整理好的；還沒決定的在 `UndecidedListView`。時間、長度，「刪掉這一個」要先過系統動作表確認（⚠️ 刪檔）。
/// 「整理這一個」只整理那一筆（S2-8，流程檔「可單獨重試」）。從首頁待轉錄列推入。
/// 2026-12-21：左右滑拿掉，兩件事都收進右邊的「⋯」，跟垃圾桶一樣。
/// 2026-11-07 統一風格：正在整理的那筆標「整理中」、被拒那行圖示＋紅字、刪不掉用狀態條講。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 標題搬到弧線上面，卡片在淡紫上。
struct PendingListView: View {
    /// 刪掉一個之後通知首頁重算數字。
    let onChange: () -> Void

    @Environment(TranscriptionQueue.self) private var queue
    @State private var recordings: [PendingRecordings.Recording] = []
    @State private var loadFailed = false
    @State private var deleteFailed = false
    @State private var processFailed = false
    @State private var recordingToDelete: PendingRecordings.Recording?
    @State private var isConfirmingDelete = false
    @State private var deleteCount = 0
    @State private var consentRequest: AIConsentRequest?
    /// 轉到一半離開這頁，就沒有畫面可以問同意。
    @State private var isShown = false
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = Token.Horizon.pageTitleSize

    private static let title = "待轉錄"

    var body: some View {
        List {
            HorizonSkySection {
                Text(Self.title)
                    .font(Token.Horizon.headline(titleSize))
                    .foregroundStyle(Token.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Token.Space.s)
                    .padding(.horizontal, Token.Space.screen)
            }
            if recordings.isEmpty {
                emptyNote
            } else {
                Section {
                    ForEach(recordings) { recording in
                        row(recording)
                            .listRowBackground(Token.Colors.rowBackground)
                    }
                } footer: {
                    Text("這些錄音還沒變成文字，有網路時會自己開始整理。"
                        + "按右邊的「⋯」可以先整理一段，或把它刪掉，刪之前會再問一次。")
                        .font(Token.Fonts.footnote)
                        .foregroundStyle(Token.Horizon.groundSecondary)
                }
            }
        }
        .horizonPage(collapsedTitle: Self.title)
        .safeAreaInset(edge: .bottom) {
            // 刪不掉要另外講，不然按了像沒反應。
            if deleteFailed {
                StatusStrip(glyph: .failed, message: "沒刪掉，錄音還在，再試一次。")
                    .padding(.horizontal, Token.Space.screen)
                    .padding(.bottom, Token.Space.s)
            } else if processFailed {
                StatusStrip(
                    glyph: .failed,
                    message: "這段沒整理成功，錄音還在。有網路時再試一次。"
                )
                .padding(.horizontal, Token.Space.screen)
                .padding(.bottom, Token.Space.s)
            }
        }
        .sensoryFeedbackIfEnabled(Token.Haptics.deleted, trigger: deleteCount)
        .navigationTitle(Self.title)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "這段還沒轉成文字，刪了就沒有了。",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible,
            presenting: recordingToDelete
        ) { recording in
            Button("刪除這個錄音", role: .destructive) {
                delete(recording)
            }
            Button("取消", role: .cancel) {}
        }
        .aiConsentPrompt($consentRequest)
        .task { reload() }
        .onAppear { isShown = true }
        .onDisappear { isShown = false }
    }

    private var emptyNote: some View {
        Text(loadFailed ? "待轉錄清單讀不到，錄音檔都還在。" : "沒有待轉錄的錄音")
            .font(Token.Fonts.body)
            .foregroundStyle(Token.Horizon.groundSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    private func processOne(_ recording: PendingRecordings.Recording) {
        processFailed = false
        Task {
            let outcome = await queue.processOne(recordingAt: recording.url)
            switch outcome {
            case .finished, .polishFailed, .draftNotSaved, .outOfAllowance, nil:
                break
            case let .awaitingConsent(transcript):
                askToPolish(transcript)
            default:
                processFailed = true
            }
            reload()
            onChange()
        }
    }

    /// 字已經轉好存好了，只差整理。還沒問過才問；說過「先不要」的照常留口語稿。
    private func askToPolish(_ transcript: Transcript) {
        guard isShown, queue.canOfferConsent(for: transcript.id) else {
            _ = queue.mergeIntoAppendTarget(transcript)
            return
        }
        consentRequest = AIConsentRequest(
            transcriptID: transcript.id,
            onRefuse: { _ = queue.mergeIntoAppendTarget(transcript) },
            onShow: { queue.offeredConsent.insert(transcript.id) },
            onAgree: { Task { _ = await queue.polishOnRequest(transcript) } }
        )
    }

    private func row(_ recording: PendingRecordings.Recording) -> some View {
        HStack(spacing: Token.Space.s) {
            details(recording)
            Menu {
                Button("整理這一個", systemImage: "text.badge.checkmark") { processOne(recording) }
                Button("刪除這個錄音…", systemImage: "trash", role: .destructive) {
                    recordingToDelete = recording
                    isConfirmingDelete = true
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(minWidth: Token.Shape.minTap, minHeight: Token.Shape.minTap)
                    .contentShape(Rectangle())
            }
            .tint(Token.Colors.link)
            .accessibilityLabel("更多")
        }
    }

    private func details(_ recording: PendingRecordings.Recording) -> some View {
        VStack(alignment: .leading, spacing: Token.Space.xs) {
            HStack(spacing: Token.Space.s) {
                Text(recording.recordedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(Token.Colors.textPrimary)
                Spacer()
                if isProcessing(recording) {
                    processingBadge
                }
            }
            Text(RecordingSheetView.formatSpoken(recording.durationSeconds))
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.textSecondary)
            // 自動整理跳過它，要使用者自己決定刪不刪（不自動刪：檔裡可能有他要的話）。
            if queue.refusedRecordings.contains(recording.id) {
                refusedNote
            }
        }
    }

    /// 流水正在轉或正在潤飾這一筆。
    private func isProcessing(_ recording: PendingRecordings.Recording) -> Bool {
        switch queue.activity {
        case let .transcribing(name, _, _), let .polishing(name):
            name == recording.id
        case .idle:
            false
        }
    }

    private var processingBadge: some View {
        HStack(spacing: Token.Space.xs) {
            ProgressView()
                .tint(Token.Colors.link)
            Text("整理中")
                .font(Token.Fonts.footnote)
                .foregroundStyle(Token.Colors.textSecondary)
        }
    }

    /// 圖示＋文字一起出現，顏色不單獨承載意義（使用規則第 4 條）。
    private var refusedNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(Token.Colors.danger)
                .accessibilityHidden(true)
            Text("OpenAI 沒收下這段，自動整理會跳過它。不要的話按「⋯」刪掉。")
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.danger)
        }
    }

    private func reload() {
        do {
            recordings = try PendingRecordings().shelves().kept
            loadFailed = false
        } catch {
            recordings = []
            loadFailed = true
        }
    }

    private func delete(_ recording: PendingRecordings.Recording) {
        Task {
            do {
                try await queue.deletePending(recording)
                recordings.removeAll { $0.id == recording.id }
                deleteFailed = false
                deleteCount += 1
                onChange()
            } catch {
                deleteFailed = true
            }
        }
    }
}
