import SwiftUI

/// 使用者按了要用 AI 的東西、但還沒同意：先記著他要做什麼，同意之後接著做，不用再按一次。
struct AIConsentRequest: Identifiable {
    let id = UUID()
    /// 為哪一篇問的：同意那一刻就記下，之後中斷了，這一篇可以接著做（`AppSettings.coverWithAIConsent`）。
    var transcriptID: UUID?
    /// 按「先不要」、往下滑掉都會叫：這次不送，畫面要收尾。
    var onRefuse: () -> Void = {}
    /// 這張頁真的升起來時叫。
    var onShow: () -> Void = {}
    let onAgree: () -> Void

    static var isNeeded: Bool {
        isNeeded(on: AIRoute.stored())
    }

    /// 走自己的金鑰、沒金鑰先不問：那時送不出去，畫面會先講金鑰，不連跳兩張。
    /// 走芋音伺服器用不到金鑰，沒同意就問。
    static func isNeeded(on route: AIRoute) -> Bool {
        guard AppSettings.shared.aiConsent != .granted else {
            return false
        }
        guard route == .ownKey else {
            return true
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
    /// 一升起來先當成不同意，按了「同意」才換掉，滑掉也就收得了尾。
    @State private var afterClosing: (() -> Void)?

    func body(content: Content) -> some View {
        content.sheet(item: $request, onDismiss: finish) { asked in
            AIConsentSheet(
                onAgree: { agree(to: asked) },
                onDecline: {
                    AppSettings.shared.declineAIConsent()
                    request = nil
                }
            )
            .onAppear {
                afterClosing = asked.onRefuse
                asked.onShow()
            }
        }
    }

    private func agree(to asked: AIConsentRequest) {
        AppSettings.shared.grantAIConsent()
        if let transcriptID = asked.transcriptID {
            AppSettings.shared.coverWithAIConsent(transcriptID)
        }
        afterClosing = asked.onAgree
        request = nil
    }

    private func finish() {
        let action = afterClosing
        afterClosing = nil
        action?()
    }
}
