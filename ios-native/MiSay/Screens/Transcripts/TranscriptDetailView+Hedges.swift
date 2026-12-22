import SwiftUI

/// 改寫稿的數字核對（2026-12-22 米：「做核對數字」）：少了原篇的「大概、左右、不到」就在底下講一句，點開看是哪幾個。
/// 打開這頁、改完字停手時各比一次；補回去就不再列。比的是原篇現在的字。
extension TranscriptDetailView {
    /// 這幾樣變了才重比。
    struct HedgeInput: Equatable {
        let isTyping: Bool
        let title: String?
        let body: String?
    }

    /// 包在這裡，主檔的 body 不用再長。
    func withHedges(_ content: some View) -> some View {
        content
            .task(id: hedgeInput) { await checkHedges() }
            .sheet(isPresented: $derived.showsHedges, onDismiss: goToPendingHedge) {
                HedgeSheet(
                    findings: derived.hedges,
                    onEdit: { derived.pendingHedge = $0 },
                    onDone: { derived.hedgesSeen = true }
                )
            }
    }

    /// 打字時、整理中不講；看過按了「完成」，這次打開就不再講。
    var lostHedgeCount: Int {
        isTyping || isLocked || derived.hedgesSeen ? 0 : derived.hedges.count
    }

    private var hedgeInput: HedgeInput {
        HedgeInput(isTyping: isTyping, title: transcript.title, body: transcript.draftText)
    }

    /// 拆出來的字就是原篇的，不用比。原篇刪了、讀不到就不講。
    private func checkHedges() async {
        guard !isTyping, !transcript.isSplit, let sourceID = transcript.sourceID,
              let body = transcript.draftText
        else {
            return
        }
        guard let source = try? TranscriptStore().load(id: sourceID), source.trashedAt == nil else {
            derived.hedges = []
            return
        }
        let check = await HedgeCheck.compare(
            source: source.displayText,
            title: transcript.title,
            body: body
        )
        guard !Task.isCancelled else {
            return
        }
        derived.hedges = check.findings
    }

    /// 那張頁收好才升鍵盤、放游標，選起那個數字。
    private func goToPendingHedge() {
        guard let finding = derived.pendingHedge else {
            return
        }
        derived.pendingHedge = nil
        guard !finding.isInTitle else {
            isTitleFocused = true
            return
        }
        guard finding.range.upperBound <= draftEdit.count else {
            return
        }
        jump(to: finding.range)
    }
}
