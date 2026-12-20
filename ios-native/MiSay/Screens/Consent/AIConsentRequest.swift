import SwiftUI

/// 使用者按了要用 AI 的東西、但還沒同意：先記著他要做什麼，同意之後接著做，不用再按一次。
struct AIConsentRequest: Identifiable {
    let id = UUID()
    /// 同意算到哪一刻起錄的篇（`AppSettings.aiConsentGrantedAt`）。
    var coversFrom = Date()
    var onDecline: () -> Void = {}
    let onAgree: () -> Void

    /// 沒金鑰先不問：那時送不出去，畫面會先講金鑰，不連跳兩張。
    static var isNeeded: Bool {
        guard AppSettings.shared.aiConsent != .granted else {
            return false
        }
        let key = (try? APIKeyStore(.claude).read()) ?? ""
        return !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 不用問就直接做；要問就升起那張頁，同意了才做。
    static func ask(
        in request: Binding<AIConsentRequest?>,
        then action: @escaping () -> Void
    ) {
        guard isNeeded else {
            action()
            return
        }
        request.wrappedValue = AIConsentRequest(onAgree: action)
    }
}

extension View {
    /// 每個會問同意的頁掛一個。頁裡升起來的頁要自己掛，不然會被蓋住。
    func aiConsentPrompt(_ request: Binding<AIConsentRequest?>) -> some View {
        modifier(AIConsentPrompt(request: request))
    }
}

/// 往下滑關掉是還沒決定：什麼都不記，這次不送。
private struct AIConsentPrompt: ViewModifier {
    @Binding var request: AIConsentRequest?
    /// 等這張收好才做：接下來可能要升起別張頁，兩張疊著會升不起來。
    @State private var afterClosing: (() -> Void)?

    func body(content: Content) -> some View {
        content.sheet(item: $request, onDismiss: finish) { asked in
            AIConsentSheet(
                onAgree: {
                    AppSettings.shared.grantAIConsent(from: asked.coversFrom)
                    close(then: asked.onAgree)
                },
                onDecline: {
                    AppSettings.shared.declineAIConsent()
                    close(then: asked.onDecline)
                }
            )
        }
    }

    private func close(then action: @escaping () -> Void) {
        afterClosing = action
        request = nil
    }

    private func finish() {
        let action = afterClosing
        afterClosing = nil
        action?()
    }
}
