import Foundation

/// 走芋音伺服器時，失敗怎麼講。伺服器有寫 `message` 的照它的（`rewriteFailureMessage`）。
extension TranscriptDetailView {
    /// 說明.md「改寫失敗」。
    static let serverRewriteFailedNote = "改寫沒有成功，原本的稿子沒動，點數沒有扣。"

    /// 改寫沒成功、伺服器也沒寫原因時講的；其他情況是 nil，照平常那套說法。
    /// 斷線、逾時不算在內：伺服器可能做完了，不能說沒扣。
    static func serverRewriteFailure(
        _ error: Error,
        route: AIRoute = AIRoute.stored()
    ) -> String? {
        guard route == .server, let failure = error as? OpenAIClient.Failure else {
            return nil
        }
        switch failure {
        case .serverError, .rejected, .invalidPath, .rateLimited:
            return serverRewriteFailedNote
        case .missingAPIKey, .invalidAPIKey, .quotaExhausted:
            return serverRewriteFailedNote
        case .consentRequired, .malformedResponse, .timedOut, .transport, .server:
            return nil
        }
    }
}

extension OpenAIClient.Failure {
    /// 使用者自己的金鑰出問題。走芋音伺服器用不到金鑰，不能再叫他去設定。
    var isAboutOwnKey: Bool {
        switch self {
        case .missingAPIKey, .invalidAPIKey, .quotaExhausted:
            true
        case .consentRequired, .invalidPath, .rateLimited, .serverError, .rejected,
             .malformedResponse, .timedOut, .transport, .server:
            false
        }
    }
}
