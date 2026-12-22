import Foundation

/// 要模型照形狀回 JSON 時帶的那份（請 AI 看整篇、拆篇）。2026-12 改送 Claude 之後，
/// `Polisher` 只取裡面的 `schema` 放進 `output_config.format`；名字留著給診斷與測試對得上是哪一種。
struct ChatResponseFormat: Encodable {
    let type = "json_schema"
    let jsonSchema: NamedSchema

    private enum CodingKeys: String, CodingKey {
        case type
        case jsonSchema = "json_schema"
    }

    struct NamedSchema: Encodable {
        /// 只能是英數、底線、減號，64 字以內。
        let name: String
        let strict = true
        let schema: JSONSchema
    }
}
