import SwiftUI

/// 打到一半的字：打開時放回來，改了就存
extension SupportChatView {
    /// 打開時把上次沒送出的字放回輸入框，只做一次
    func restoreDraft() {
        guard !draftRestored else {
            return
        }
        draftRestored = true
        let saved = draftBox.text(for: conversationID)
        if draft.isEmpty, !saved.isEmpty {
            draft = saved
        }
    }

    /// 存下還沒送成功的字。delivered 是剛送成功的那一則，不算在內
    func keepDraft(except delivered: String? = nil) {
        guard draftRestored else {
            return
        }
        let waiting = thread.outgoing.filter { $0.clientID != delivered }.map(\.text)
        let text = SupportChatDraftBox.pending(outgoing: waiting, draft: draft)
        draftBox.save(text, for: conversationID)
    }
}
