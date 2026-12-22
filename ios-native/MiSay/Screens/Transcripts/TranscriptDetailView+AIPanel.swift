import SwiftUI

/// 底下「AI」那顆開的面板（2026-12-15 米選文字稿頁 V2）。看整篇、拆篇、再整理能不能按，
/// 照搬它們還在右上「⋯」時的條件。點了先收面板，收好了（`onDismiss`）才開那件事自己的頁。
extension TranscriptDetailView {
    var aiPanel: TranscriptAIPanel {
        TranscriptAIPanel(
            canRewrite: !isPolishing && !currentText.isEmpty && rewritingKind == nil,
            rewritesTitle: rewritesTitle,
            hasDraft: transcript.draftText != nil,
            canReadDraft: !isPolishing && !currentText.isEmpty,
            repolishStyle: transcript.strongerPolishStyle,
            canRepolish: !isLocked,
            onChoose: { choice in
                aiPanelChoice = choice
                showsAIPanel = false
            }
        )
    }

    func openAIPanel() {
        aiPanelChoice = nil
        showsAIPanel = true
    }

    /// 面板收好才叫。
    func runAIPanelChoice() {
        guard let choice = aiPanelChoice else {
            return
        }
        aiPanelChoice = nil
        switch choice {
        case let .rewrite(kind):
            AIConsentRequest.ask(in: $consentRequest) { rewriteFromPanel(kind) }
        case .rewrites:
            openRewrites()
        case .review:
            showsReview = true
        case .split:
            openSplit()
        case .repolish:
            AIConsentRequest.ask(in: $consentRequest) { isConfirmingRepolish = true }
        }
    }

    /// 改寫中講在改哪一種；有改寫好的寫幾份。點了開改寫那張頁，不用為了看舊的再送一次。
    private var rewritesTitle: String? {
        if let rewritingKind {
            return "改寫中：" + rewritingKind.title
        }
        return rewriteCount > 0 ? Self.rewriteMenuTitle(copies: rewriteCount) : nil
    }

    /// 跟在改寫那張頁點一種一樣：開那張頁、帶著上次打的補充要求送出，改寫中、改好、失敗都在那張頁上看。
    /// 補充要求太長就不送（那張頁上六種也按不下去），開著那張頁讓紅字講。
    private func rewriteFromPanel(_ kind: RewriteKind) {
        openRewrites()
        let instruction = derived.instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard instruction.count <= RewriteKind.maxInstructionCharacters else {
            return
        }
        startRewrite(kind, instruction: RewriteKind.cleanedInstruction(instruction))
    }
}
