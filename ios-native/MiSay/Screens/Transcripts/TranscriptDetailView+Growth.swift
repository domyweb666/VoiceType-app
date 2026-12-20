import SwiftUI

/// 看得到這篇長大（2026-12-20 米：「開工」，依 12/20 交接）：「⋯」裡的成長紀錄、動作列上面那排改寫卡。
extension TranscriptDetailView {
    /// 包在這裡，主檔的 body 不用再長。
    func withGrowth(_ content: some View) -> some View {
        content
            .sheet(isPresented: $showsGrowth) { GrowthSheet(transcript: transcript) }
    }

    /// 還沒整理成文字稿、一個字都沒有的，沒有東西可以看。
    @ViewBuilder
    var growthMenuItem: some View {
        if transcript.draftText != nil, !Transcript.isBlank(currentText) {
            Button(action: openGrowth) {
                Label("這篇一路長大", systemImage: "chart.line.uptrend.xyaxis")
            }
            .disabled(isLocked)
        }
    }

    /// 那張頁看的是存好的那份，先把手上的字存掉。
    private func openGrowth() {
        flushAutosave()
        showsGrowth = true
    }

    @ViewBuilder
    var rewriteCards: some View {
        if !derived.cards.isEmpty {
            RewriteCards(
                cards: derived.cards,
                canOpen: rewritingKind == nil && !split.isRunning,
                onOpen: openCard,
                onAdd: openRewrites
            )
        }
    }

    private func openCard(_ id: UUID) {
        if let target = derived.rewritten.first(where: { $0.id == id }) {
            openRelated(target)
        }
    }
}
