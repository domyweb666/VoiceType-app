import Foundation

/// 芋音伺服器回了不是 2xx。只在連線層裡面用，丟給外面的是 `failure`。
struct RefusedReply: Error {
    private static let firstServerErrorStatus = 500

    let failure: OpenAIClient.Failure
    /// 伺服器的代碼。正文不是說好的樣子（例如中間的主機回的錯誤頁）就是 nil，不自動重送。
    let code: String?
    let unit: String?
    /// `clock`：伺服器現在的時間，秒。
    let serverSeconds: Double?
    /// 這次用哪把金鑰簽的。註冊那兩步沒有。
    var keyID: String?

    init(statusCode: Int, data: Data) {
        let body = try? JSONDecoder().decode(RefusedBody.self, from: data)
        code = body?.error
        unit = body?.unit
        serverSeconds = body?.now
        guard let body, let message = body.message, !message.isEmpty else {
            let isServerSide = statusCode >= Self.firstServerErrorStatus
            failure = isServerSide
                ? .serverError(statusCode: statusCode)
                : .rejected(statusCode: statusCode)
            return
        }
        let refusal = ServerRefusal(
            statusCode: statusCode,
            error: body.error,
            message: message,
            need: body.need,
            left: body.left,
            unit: body.unit,
            nextAt: body.nextAt.map { Date(timeIntervalSince1970: $0) },
            cost: body.cost
        )
        failure = .server(refusal)
    }
}

private struct RefusedBody: Decodable {
    let error: String
    let message: String?
    let now: Double?
    let need: Int?
    let left: Int?
    let unit: String?
    let nextAt: Double?
    let cost: Int?

    enum CodingKeys: String, CodingKey {
        case error, message, now, need, left, unit, cost
        case nextAt = "next_at"
    }
}

extension ServerRefusal {
    /// 這支手機沒有 App Attest、或 Apple 不認：還沒送就停。字照伺服器的 `attest_failed`。
    static let deviceUnverified = ServerRefusal(
        statusCode: 401,
        error: "attest_failed",
        message: "這支手機驗證不過，再試一次。"
    )

    /// 金鑰圈一時讀不到、Apple 的驗證一時連不上：過一會兒會好，代碼用伺服器暫時出錯的那個。
    static let deviceUnavailable = ServerRefusal(
        statusCode: 503,
        error: "unavailable",
        message: deviceUnverified.message
    )

    /// 這個 `request_id` 不能再用：存著的要丟掉，不然之後每次送都是同一個錯。
    var needsNewRequestID: Bool {
        error == "already_done" || error == "request_mismatch"
    }
}
