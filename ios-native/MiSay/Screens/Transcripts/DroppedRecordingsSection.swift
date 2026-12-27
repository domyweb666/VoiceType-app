import SwiftUI

/// 垃圾桶裡「不要的錄音」那一區（2026-12-25）：放回去會回到「還沒決定」，立刻刪一定先問。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：淡紫上的次要字換深一點的。
struct DroppedRecordingsSection: View {
    let items: [PendingRecordings.Dropped]
    let onRestore: (PendingRecordings.Dropped) -> Void
    let onDelete: (PendingRecordings.Dropped) -> Void

    static let title = "不要的錄音"
    static let note = "放 \(TranscriptStore.trashKeepDays) 天後自動刪掉，轉出來的字也一起刪。"
        + "放回去的在錄音頁上面的「還沒決定」。"

    var body: some View {
        Section {
            ForEach(items) { row($0) }
        } header: {
            Text(Self.title)
                .foregroundStyle(Token.Horizon.groundSecondary)
        } footer: {
            Text(Self.note)
                .font(Token.Fonts.footnote)
                .foregroundStyle(Token.Horizon.groundSecondary)
        }
        .listRowBackground(Token.Colors.rowBackground)
    }

    /// 「還有 12 天 · 今天 09:12 · 2 分 17 秒」
    static func details(of item: PendingRecordings.Dropped, now: Date = .now) -> String {
        let recording = item.recording
        let parts = [
            TrashView.daysLeftText(trashedAt: item.droppedAt, now: now),
            UndecidedListView.dayAndTime(recording.recordedAt, now: now),
            RecordingSheetView.formatSpoken(recording.durationSeconds),
        ]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    private func row(_ item: PendingRecordings.Dropped) -> some View {
        let text = PendingRecordings.transcribedText(ofRecordingAt: item.recording.url)
        return HStack(spacing: Token.Space.s) {
            VStack(alignment: .leading, spacing: Token.Space.xs) {
                Text(Self.details(of: item))
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
                Text(text.isEmpty ? "沒有轉出字" : PlainTextExport.opening(of: text))
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Colors.textPrimary)
                    .lineLimit(2)
            }
            Spacer(minLength: Token.Space.s)
            Menu {
                Button("放回還沒決定", systemImage: "arrow.uturn.backward") { onRestore(item) }
                Button("立刻刪除這段…", systemImage: "trash", role: .destructive) {
                    onDelete(item)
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
}
