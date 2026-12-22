import SwiftUI

/// 「匯出」（2026-11-24 Y1）：複製、分享、存檔都收進 `ExportSheet`。2026-12-10 從右上搬到底下動作列。
extension TranscriptDetailView {
    func openExport() {
        guard !currentText.isEmpty else {
            return
        }
        flushAutosave()
        flushTitle()
        showsExport = true
    }

    /// 帶出去的是編輯框裡現在的字：剛才那次存檔失敗，匯出的也不能是舊的。
    var exportSheet: some View {
        var exported = transcript
        if transcript.draftText != nil {
            exported.draftText = draftEdit
        }
        return ExportSheet(transcript: exported)
    }

    static let noteSeconds: Double = 2

    /// 底下那行講一下就收：跟「已複製」一樣停 2 秒。
    func showNote(_ message: String) {
        note = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.noteSeconds))
            if note == message {
                note = nil
            }
        }
    }
}
