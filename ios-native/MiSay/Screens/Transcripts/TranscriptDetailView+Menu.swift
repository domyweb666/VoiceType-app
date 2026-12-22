import SwiftUI

/// 詳情頁右上的「⋯」（K 組塊拆檔：主檔快到 300 行）。
/// 2026-11-26 米：「那些選單功能，我覺得太複雜了」。第一層只留常用的，其餘收進「其他」，一項都沒刪：
/// 潤飾說明搬到「其他」最下面。2026-12-10 常用的搬到底下動作列（`TranscriptActionBar`），大綱與尋找回到第一層。
/// 2026-12-15 米選文字稿頁 V2：攤平成一層，「其他」拿掉；看整篇、拆篇、再整理搬到底下「AI」的面板，
/// 這裡只剩找東西、這篇的資料、刪除，潤飾說明放最下面當小字。
extension TranscriptDetailView {
    var moreMenu: some View {
        Menu {
            // 2026-12-10：接著錄、改寫搬到底下動作列；大綱與尋找搬回來（打字時右上只剩完成）。
            if transcript.draftText != nil {
                Button {
                    showsOutline = true
                } label: {
                    Label("大綱與尋找", systemImage: "list.bullet.indent")
                }
                .disabled(isLocked)
            }
            Divider()
            sourceMenuItem
            writingMenuItems
                .disabled(isLocked)
            growthMenuItem
            // W6：標籤，清單可以照標籤篩。
            Button {
                knownTags = Self.loadKnownTags()
                showsTags = true
            } label: {
                Label(Self.tagMenuTitle(transcript.tags ?? []), systemImage: "tag")
            }
            goalMenuItem
            threadsPartsMenuItem
            openSourceMenuItem
            Divider()
            Button(role: .destructive) {
                isConfirmingDelete = true
            } label: {
                Label("刪除這篇", systemImage: "trash")
            }
            polishNoteSection
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("更多")
    }

    /// 片 F4：看得出這篇用哪種潤飾、哪個模型。只是說明，按不下去，所以放最下面。
    /// Y5：改寫來的講改寫成哪一種、當時的補充要求；拆出來的也講一聲。
    @ViewBuilder
    private var polishNoteSection: some View {
        if transcript.isDerived {
            derivedNoteSection
        } else if let model = transcript.polishModel {
            Section {
                Text(Self.polishNote(model: model, style: transcript.polishStyle))
            }
        }
    }

    /// Y6：三種看法一種都沒有就不出現。
    @ViewBuilder
    private var sourceMenuItem: some View {
        let hasRecording = RetainedRecordings().exists(for: transcript.id)
        if !SourceSheet.modes(for: transcript, hasRecording: hasRecording).isEmpty {
            Button {
                showsSource = true
            } label: {
                Label("錄音與原稿", systemImage: "waveform")
            }
        }
    }

    var sourceSheet: some View {
        SourceSheet(
            transcript: transcript,
            recordingURL: RetainedRecordings().existingURL(for: transcript.id),
            queue: queue,
            onRetranscribe: { retranscribesAfterSource = true }
        )
    }
}
