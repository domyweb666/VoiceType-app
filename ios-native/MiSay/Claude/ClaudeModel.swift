import Foundation

/// 2026-12-20 米：「不要綁具體模型，而是綁類別…預設都用該最新的」。程式只認這兩系，
/// 實際送哪一版由 `ModelCatalog` 決定。Claude 沒有「永遠指向最新版」的名字，要自己看清單挑。
enum ClaudeModelFamily: String, CaseIterable {
    case sonnet
    case haiku

    /// 出這版 App 時測過的那一版：還沒問到清單、新版不能用時拿它頂著。
    var builtInModel: String {
        switch self {
        case .sonnet:
            "claude-sonnet-5-5"
        case .haiku:
            "claude-haiku-5-5"
        }
    }

    /// 模型名的寫法是 `claude-系列-版號`；認不得的回 nil。
    init?(modelID: String) {
        let match = Self.allCases.first { modelID.hasPrefix("claude-\($0.rawValue)-") }
        guard let match else {
            return nil
        }
        self = match
    }

    /// 這一系現在能用的，新的在前（清單本來就是新的在前）。要退役的不挑；
    /// 我們的請求會帶 effort low、有幾種要 JSON，不支援這兩樣的也不挑。
    func candidates(in models: [ClaudeModel]) -> [String] {
        models.filter { $0.line == rawValue && $0.isActive && $0.fitsRequests }.map(\.id)
    }
}

/// `GET /v1/models` 裡的一個模型，只收挑版本用得到的欄位（2026-12-20 打真的 API 對過）。
struct ClaudeModel: Decodable {
    let id: String
    let line: String?
    let lifecycle: String?
    let capabilities: ClaudeModelCapabilities?

    var isActive: Bool {
        lifecycle == "active"
    }

    var fitsRequests: Bool {
        capabilities?.effort?.low?.supported == true
            && capabilities?.structuredOutputs?.supported == true
    }
}

/// `ClaudeModel` 的 `capabilities`。拆出來是因為型別只准包一層（SwiftLint nesting）。
struct ClaudeModelCapabilities: Decodable {
    let effort: Effort?
    let structuredOutputs: Support?

    private enum CodingKeys: String, CodingKey {
        case effort
        case structuredOutputs = "structured_outputs"
    }

    struct Effort: Decodable {
        let low: Support?
    }

    struct Support: Decodable {
        let supported: Bool
    }
}
