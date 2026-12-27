import SwiftUI

/// 底下那一行狀態要講哪一件（2026-12-20 從主檔搬來：多了這次的小結，主檔快到 300 行）。
/// 優先順序在 `TranscriptStatusStrip.kind`。
extension TranscriptDetailView {
    @ViewBuilder
    var statusStrip: some View {
        if let droppedRecording {
            StatusStrip(
                glyph: .done,
                message: RecordingSheetView.droppedText(seconds: droppedRecording.durationSeconds),
                actionTitle: "復原",
                action: { undoDrop(droppedRecording) }
            )
            .padding(.horizontal, Token.Space.screen)
            .padding(.bottom, Token.Space.s)
        } else if statusKind != .hidden {
            TranscriptStatusStrip(
                kind: statusKind,
                onCancel: cancelPolish,
                onRetry: polishThis,
                onOpenRecap: openRecapSource,
                onOpenHedges: { derived.showsHedges = true }
            )
            .padding(.horizontal, Token.Space.screen)
            .padding(.bottom, Token.Space.s)
            .transition(.stripSlide)
        }
    }

    var statusKind: TranscriptStatusStrip.Kind {
        TranscriptStatusStrip.kind(
            isPolishing: isPolishing,
            polishFailed: polishFailed,
            saveFailed: saveFailed,
            titleSaveFailed: titleSaveFailed,
            isEmpty: currentText.isEmpty && !transcript.isWritten && !transcript.isDerived,
            showsCopied: showsCopied,
            note: note,
            recap: feel.recap,
            untidied: untidiedCount,
            lostHedges: lostHedgeCount,
            possiblyMissing: transcript.possiblyMissingSegments ?? []
        )
    }
}
