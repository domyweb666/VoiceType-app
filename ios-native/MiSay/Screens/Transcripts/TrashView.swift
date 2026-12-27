import SwiftUI

/// 文字稿清單 →「垃圾桶」（2026-11-24）：刪掉的篇放 30 天。每篇右邊一顆「⋯」，可以放回清單、立刻刪掉
/// （2026-12-21 左右滑拿掉）。立刻刪掉一定先問，那篇留著的錄音跟著刪。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 矮天空，跟文字稿清單一樣；卡片在淡紫上。
struct TrashView: View {
    /// 放回或刪掉之後叫：清單要重讀。
    let onChange: () -> Void

    @Environment(TranscriptionQueue.self) private var queue
    @State private var transcripts: [Transcript] = []
    @State private var loadFailed = false
    @State private var unlistedCount = 0
    @State private var problem: String?
    @State private var doomed: Transcript?
    @State private var isConfirmingDelete = false
    @State private var deleteCount = 0
    /// 2026-12-25：按了「不要這段」的錄音也在這裡放 30 天。
    @State private var droppedRecordings: [PendingRecordings.Dropped] = []
    @State private var doomedRecording: PendingRecordings.Dropped?
    @State private var isConfirmingRecordingDelete = false

    static let note = "放 \(TranscriptStore.trashKeepDays) 天後自動刪掉，留著的錄音也一起刪。"
        + "垃圾桶裡的篇不會進備份，也不算在統計裡。"

    /// 2026-11-26 overnight 2：有幾篇一時讀不到時才出現，平常不說。
    static func unlistedNote(_ count: Int) -> String {
        "有 \(count) 篇讀不到，沒列在這裡。"
    }

    var body: some View {
        List {
            HorizonSkySection(gap: Token.Space.s) {
                Color.clear.frame(height: .zero)
            }
            if unlistedCount > 0 {
                Text(Self.unlistedNote(unlistedCount))
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Colors.textSecondary)
                    .listRowBackground(Token.Colors.rowBackground)
            }
            if !transcripts.isEmpty {
                Section {
                    ForEach(transcripts) { row($0) }
                } footer: {
                    Text(Self.note)
                        .font(Token.Fonts.footnote)
                        .foregroundStyle(Token.Horizon.groundSecondary)
                }
                .listRowBackground(Token.Colors.rowBackground)
            }
            if !droppedRecordings.isEmpty {
                DroppedRecordingsSection(
                    items: droppedRecordings,
                    onRestore: restoreRecording,
                    onDelete: confirmDeleteRecording
                )
            }
        }
        .horizonPage()
        .overlay { emptyNote }
        .safeAreaInset(edge: .bottom) {
            if let problem {
                StatusStrip(glyph: .failed, message: problem)
                    .padding(.horizontal, Token.Space.screen)
                    .padding(.bottom, Token.Space.s)
            }
        }
        .sensoryFeedbackIfEnabled(Token.Haptics.deleted, trigger: deleteCount)
        .navigationTitle("垃圾桶")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "真的刪掉這篇？",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible,
            presenting: doomed
        ) { transcript in
            Button("刪除這篇文字稿", role: .destructive) { deleteNow(transcript) }
            Button("取消", role: .cancel) {}
        } message: { _ in
            Text("刪了救不回來，留著的錄音也會一起刪。")
        }
        .confirmationDialog(
            "真的刪掉這段錄音？",
            isPresented: $isConfirmingRecordingDelete,
            titleVisibility: .visible,
            presenting: doomedRecording
        ) { item in
            Button("刪除這段錄音", role: .destructive) { deleteRecordingNow(item) }
            Button("取消", role: .cancel) {}
        } message: { _ in
            Text("刪了救不回來，轉出來的字也會一起刪。")
        }
        .task { reload() }
    }

    /// 「還有 12 天」；到期還沒清的寫「今天會刪」。沒記時間的不會自動刪，不寫。
    static func daysLeftText(trashedAt: Date?, now: Date = .now) -> String? {
        guard let trashedAt else {
            return nil
        }
        let days = TranscriptStore.daysLeft(trashedAt: trashedAt, now: now)
        return days > 0 ? "還有 \(days) 天" : "今天會刪"
    }

    /// 寫過又全刪的那篇，正文是空的：拿最後留的那版認。
    static func rowText(for transcript: Transcript) -> String {
        if let title = TranscriptListView.rowTitle(of: transcript) {
            return title
        }
        let text = transcript.displayText
        guard Transcript.isBlank(text), let kept = transcript.versions?.last else {
            return PlainTextExport.opening(of: text)
        }
        return PlainTextExport.opening(of: kept.text)
    }

    private func row(_ transcript: Transcript) -> some View {
        HStack(spacing: Token.Space.s) {
            VStack(alignment: .leading, spacing: Token.Space.xs) {
                if let daysLeft = Self.daysLeftText(trashedAt: transcript.trashedAt) {
                    Text(daysLeft)
                        .font(Token.Fonts.footnote)
                        .foregroundStyle(Token.Colors.textSecondary)
                }
                Text(Self.rowText(for: transcript))
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Colors.textPrimary)
                    .lineLimit(2)
            }
            Spacer(minLength: Token.Space.s)
            Menu {
                Button("放回清單", systemImage: "arrow.uturn.backward") { restore(transcript) }
                Button("立刻刪除這篇…", systemImage: "trash", role: .destructive) {
                    confirmDelete(transcript)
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

    @ViewBuilder
    private var emptyNote: some View {
        if !droppedRecordings.isEmpty {
            // 下面有錄音可看，不蓋住它；文字稿讀不到由底下那條講。
            EmptyView()
        } else if loadFailed {
            ContentUnavailableView {
                Label("垃圾桶一時讀不到", systemImage: "exclamationmark.triangle")
            } description: {
                Text("檔案都還在，等一下再打開這頁。")
            }
        } else if transcripts.isEmpty, unlistedCount == 0 {
            ContentUnavailableView {
                Label("垃圾桶是空的", systemImage: "trash")
            } description: {
                Text("刪掉的文字稿、不要的錄音會在這裡放 \(TranscriptStore.trashKeepDays) 天。")
            }
        }
    }

    private func reload() {
        droppedRecordings = (try? PendingRecordings().shelves().dropped) ?? []
        do {
            let store = TranscriptStore()
            let loaded = try store.loadTrash()
            unlistedCount = try store.unlistedTrashCount(shown: loaded)
            transcripts = loaded
            loadFailed = false
        } catch {
            transcripts = []
            unlistedCount = 0
            loadFailed = true
            if !droppedRecordings.isEmpty {
                problem = "垃圾桶裡的文字稿一時讀不到，檔案都還在。"
            }
        }
    }

    private func restore(_ transcript: Transcript) {
        do {
            try TranscriptStore().restoreFromTrash(id: transcript.id)
            problem = nil
        } catch {
            problem = "沒放回去，這篇還在垃圾桶。再試一次。"
        }
        reload()
        onChange()
    }

    private func confirmDelete(_ transcript: Transcript) {
        doomed = transcript
        isConfirmingDelete = true
    }

    private func deleteNow(_ transcript: Transcript) {
        do {
            if try TranscriptStore().deleteFromTrash(id: transcript.id) {
                RetainedRecordings().remove(for: [transcript.id], excluding: queue.inFlight)
            }
            problem = nil
            deleteCount += 1
        } catch {
            problem = "沒刪掉，這篇還在垃圾桶。再試一次。"
        }
        reload()
        onChange()
    }
}

/// 不要的錄音：放回去、立刻刪。
private extension TrashView {
    func restoreRecording(_ item: PendingRecordings.Dropped) {
        do {
            try queue.restoreDropped(recordingAt: item.recording.url)
            problem = nil
        } catch {
            problem = "沒放回去，這段還在垃圾桶。再試一次。"
        }
        reload()
        onChange()
    }

    func confirmDeleteRecording(_ item: PendingRecordings.Dropped) {
        doomedRecording = item
        isConfirmingRecordingDelete = true
    }

    /// 還在手機上轉字的要先等它停，所以不是馬上就刪完。
    func deleteRecordingNow(_ item: PendingRecordings.Dropped) {
        Task {
            do {
                try await queue.deleteDropped(recordingAt: item.recording.url)
                problem = nil
                deleteCount += 1
            } catch {
                problem = "沒刪掉，這段還在垃圾桶。再試一次。"
            }
            reload()
            onChange()
        }
    }
}
