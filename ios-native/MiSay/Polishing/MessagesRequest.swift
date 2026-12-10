import Foundation

/// 送給 Claude Messages API（`POST /v1/messages`）的正文。2026-12-10 米：「文字潤飾編輯換成 Claude API」。
/// system 是頂層欄位、口語稿只在 user 那一則（安全標準五照舊）。不帶 thinking：Claude Opus 5.5 一律會想，
/// 帶 disabled 會被拒；想多深只靠 `output_config.effort`。
struct MessagesRequest: Encodable {
    let model: String
    let maxTokens: Int
    let system: String
    let messages: [MessagesTurn]
    let outputConfig: OutputConfig
    /// 被安全分類擋下時，伺服器自己換一個模型再答（要配 `ClaudeClient.fallbackBeta` 那個標頭）。
    let fallbacks: String

    private enum CodingKeys: String, CodingKey {
        case model
        case maxTokens = "max_tokens"
        case system
        case messages
        case outputConfig = "output_config"
        case fallbacks
    }

    struct OutputConfig: Encodable {
        let effort: String
        /// 要 JSON 的才帶；nil 時整個欄位不送（Encodable 合成的會略過 nil）。
        let format: OutputFormat?
    }

    struct OutputFormat: Encodable {
        let type = "json_schema"
        let schema: JSONSchema
    }
}

/// Messages API 的一則對話。這裡只送一則 user。
struct MessagesTurn: Encodable {
    let role: String
    let content: String
}

/// Claude 回來的正文：content 是一串區塊，只收 type 是 text 的；thinking 區塊照收不讀。
struct MessagesResponse: Decodable {
    let content: [ContentBlock]
    let stopReason: String?

    private enum CodingKeys: String, CodingKey {
        case content
        case stopReason = "stop_reason"
    }

    struct ContentBlock: Decodable {
        let type: String
        let text: String?
    }

    /// 全部文字區塊接起來。
    var text: String {
        content.filter { $0.type == "text" }.compactMap(\.text).joined()
    }
}
