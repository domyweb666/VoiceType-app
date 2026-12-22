import Foundation

/// 方塊 M4：口語稿 → 草稿；W1 起也把文字稿改寫成別的格式。system 與 user 分開送（安全標準五）、只送這一篇、回來的當純文字。
/// 只對可重試的錯誤重試，最多 3 次（PRD）。整理的模型與潤飾方式由 M7 決定（`polishModel`），
/// 改寫類用 `writingModel`；提示詞全文在 `PolishStyle`。
/// 2026-12-10 米：「文字潤飾編輯換成 Claude API」。從 OpenAI chat completions 換成 Claude Messages
/// API（`ClaudeClient`）。
struct Polisher {
    enum Failure: Error, Equatable {
        case malformedResponse
        case emptyDraft
        /// 回來了但沒有正常結束（`stop_reason` 是 max_tokens 之類）：半篇不存，當失敗（S2-2）。
        case incomplete
        /// Claude 的安全分類拒絕這一篇（`stop_reason` 是 refusal），換模型也沒接住。
        case refused
    }

    /// 整理（錄完整理、錄音中邊錄邊整理、再整理）用的模型。設定裡的 `polishModel` 就是這個。
    /// 2026-12-20 米兩篇盲測都選 Sonnet（原本 12-16 定 Haiku，會多寫沒講的話、改到意思）。
    /// 同一天米：「不要綁具體模型，而是綁類別」：這三個都只定哪一系，版本由 `ModelCatalog` 挑最新的。
    static var tidyModel: String {
        ModelCatalog().current(.sonnet)
    }

    /// 自動取標題用的模型：只要一行字，用便宜的就夠。2026-12-16 米：「取標題…換成Haiku 5.5」。
    static var titleModel: String {
        ModelCatalog().current(.haiku)
    }

    /// 改寫成、看整篇、拆成幾篇、潤飾這段用的模型。
    /// 2026-12-16 米：「改寫、看整篇、拆篇、潤飾這段用 Sonnet 5.5」。
    static var writingModel: String {
        ModelCatalog().current(.sonnet)
    }

    /// 想多深。Haiku 5.5 預設 medium、Sonnet 5.5 預設 high，都太慢：low 第一個字來得快，整理與改寫也夠用。
    static let effort = "low"
    /// 一次回答最多幾個 token（含思考）。不串流的請求不拉太高，長稿本來就分塊送（`PolishChunks`）。
    static let maxTokens = 16000
    /// 被安全分類擋下時，伺服器照被擋的種類自己換模型再答。
    static let fallbacks = "default"
    /// Haiku 沒有伺服器端換模型（2026-12-16 查 Claude API 遷移指南：帶 "default" 被擋還是被擋），
    /// 這個開頭的模型不送 `fallbacks`，也不帶它的 beta 標頭。
    static let noFallbackModelPrefix = "claude-haiku-"
    static let maxAttempts = 3
    static let retryBaseDelaySeconds: Double = 2
    static let endpointPath = "/v1/messages"

    /// 以前存在設定裡的 OpenAI 模型名，換成 Claude 之後一律當沒設。設定裡存的是整理用的模型，
    /// 所以退回 `tidyModel`。
    static func supportedModel(_ stored: String?) -> String {
        guard let stored, stored.hasPrefix("claude-") else {
            return tidyModel
        }
        return stored
    }

    /// 這個模型的請求要不要帶 `fallbacks` 與 `ClaudeClient.fallbackBeta`。
    static func usesFallbacks(_ model: String) -> Bool {
        !model.hasPrefix(noFallbackModelPrefix)
    }

    private let client: ClaudeClient
    private let retryBaseDelaySeconds: Double
    private let catalog: ModelCatalog

    init(
        client: ClaudeClient = ClaudeClient(),
        retryBaseDelaySeconds: Double = Polisher.retryBaseDelaySeconds,
        catalog: ModelCatalog = ModelCatalog()
    ) {
        self.client = client
        self.retryBaseDelaySeconds = retryBaseDelaySeconds
        self.catalog = catalog
    }

    /// 自訂詞彙（F2）接在 system 提示詞後面，口語稿永遠只在 user 那一則。
    func polish(
        rawText: String,
        model: String,
        style: PolishStyle,
        vocabulary: [String]
    ) async throws -> String {
        let system = Self.systemContent(prompt: style.prompt, vocabulary: vocabulary)
        return try await complete(
            system: system,
            user: style.userContent(rawText: rawText),
            model: model
        )
    }

    /// W1 改寫成別的格式：從文字稿出發，整篇一次送（長度上限在 `RewriteKind`）。
    /// 詞彙照帶，人名品牌才不會在改寫時又寫錯。
    /// W2：使用者這次多打的一句要求接在最後（`RewriteKind.systemContent`）。
    func rewrite(
        text: String,
        kind: RewriteKind,
        model: String,
        vocabulary: [String],
        instruction: String? = nil
    ) async throws -> String {
        let base = Self.systemContent(prompt: kind.prompt, vocabulary: vocabulary)
        return try await complete(
            system: RewriteKind.appending(instruction, to: base),
            user: RewriteKind.userContent(text: text),
            model: model,
            timeoutSeconds: RewriteKind.requestTimeoutSeconds
        )
    }

    /// W4 改一段：只送選起來的那段，加上前後各一小段讓模型看得懂在講什麼；回來的只有改好的那段。
    /// 「自己講怎麼改」的那句要求接在最後，跟改寫的補充要求同一套。
    func rewritePassage(
        _ passage: PassageContext,
        kind: PassageRewriteKind,
        model: String,
        vocabulary: [String],
        instruction: String? = nil
    ) async throws -> String {
        let base = Self.systemContent(prompt: kind.prompt, vocabulary: vocabulary)
        return try await complete(
            system: RewriteKind.appending(instruction, to: base),
            user: PassageRewriteKind.userContent(passage),
            model: model
        )
    }

    /// 請 AI 看整篇：只要意見，回來的是 JSON，形狀在 `ReviewResult.parse` 驗。
    func review(
        text: String,
        kind: ReviewKind,
        model: String,
        vocabulary: [String]
    ) async throws -> ReviewResult {
        let content = try await complete(
            system: Self.systemContent(prompt: kind.prompt, vocabulary: vocabulary),
            user: RewriteKind.userContent(text: text),
            model: model,
            responseFormat: kind.responseFormat
        )
        return try ReviewResult.parse(content, kind: kind)
    }

    /// 這趟講了幾件事：文字稿切成編號的單位送出去，只收標題、摘要、段號；正文從原稿接回來。
    func splitTopics(
        text: String,
        model: String,
        vocabulary: [String]
    ) async throws -> TopicSplit {
        let units = TopicUnits.cut(text)
        let content = try await complete(
            system: Self.systemContent(prompt: TopicSplit.prompt, vocabulary: vocabulary),
            user: RewriteKind.userContent(text: TopicUnits.numbered(units)),
            model: model,
            responseFormat: TopicSplit.responseFormat
        )
        return try TopicSplit.parse(content, units: units)
    }

    /// 整理好之後替這篇取標題（`AutoTitle`）：只送文字稿開頭，回來的先清過，清完是空的算失敗。
    /// 詞彙照帶，標題裡的人名品牌才寫得對。
    func title(text: String, vocabulary: [String]) async throws -> String {
        let opening = String(text.prefix(AutoTitle.maxSourceCharacters))
        let content = try await complete(
            system: Self.systemContent(prompt: AutoTitle.prompt, vocabulary: vocabulary),
            user: RewriteKind.userContent(text: opening),
            model: catalog.current(.haiku),
            responseFormat: AutoTitle.responseFormat
        )
        return try AutoTitle.parse(content)
    }
}

// MARK: - 送出與收回

extension Polisher {
    /// 潤飾、改寫、看整篇、拆篇、取標題共用。模型退役了、或新版不收這種請求，就換同一系的另一版再送，
    /// 換了真的成功才記下來（`ModelCatalog`）。
    private func complete(
        system: String,
        user: String,
        model: String,
        responseFormat: ChatResponseFormat? = nil,
        timeoutSeconds: TimeInterval = OpenAIClient.requestTimeoutSeconds
    ) async throws -> String {
        func send(to chosen: String) async throws -> String {
            try await requestDraft(
                system: system,
                user: user,
                model: chosen,
                responseFormat: responseFormat,
                timeoutSeconds: timeoutSeconds
            )
        }
        let first = catalog.usable(Self.supportedModel(model))
        do {
            return try await send(to: first)
        } catch let failure as OpenAIClient.Failure {
            let others = await catalog.replacements(for: first, after: failure, client: client)
            for other in others {
                do {
                    let draft = try await send(to: other)
                    catalog.replace(first, with: other)
                    return draft
                } catch OpenAIClient.Failure.rejected {
                    DiagnosticLog.shared.record("\(first) 被拒，換 \(other) 也被拒")
                }
            }
            throw failure
        }
    }

    /// 送一次 Messages API，可重試的錯誤重試，回來的當純文字。
    private func requestDraft(
        system: String,
        user: String,
        model: String,
        responseFormat: ChatResponseFormat?,
        timeoutSeconds: TimeInterval
    ) async throws -> String {
        let usesFallbacks = Self.usesFallbacks(model)
        let request = MessagesRequest(
            model: model,
            maxTokens: Self.maxTokens,
            system: system,
            messages: [MessagesTurn(role: "user", content: user)],
            outputConfig: MessagesRequest.OutputConfig(
                effort: Self.effort,
                format: responseFormat.map {
                    MessagesRequest.OutputFormat(schema: $0.jsonSchema.schema.withoutLimits)
                }
            ),
            fallbacks: usesFallbacks ? Self.fallbacks : nil
        )
        let body: Data
        do {
            body = try JSONEncoder().encode(request)
        } catch {
            throw Failure.malformedResponse
        }
        let data = try await OpenAIClient.retrying(
            maxAttempts: Self.maxAttempts,
            baseDelaySeconds: retryBaseDelaySeconds
        ) {
            try await client.send(
                path: Self.endpointPath,
                method: "POST",
                body: body,
                contentType: "application/json",
                timeoutSeconds: timeoutSeconds,
                beta: usesFallbacks ? ClaudeClient.fallbackBeta : nil
            )
        }
        return try Self.draft(from: data)
    }

    /// 回應先驗形狀再拿字。stop_reason 是 end_turn（或沒帶）才收；max_tokens 是被截斷、
    /// refusal 是被擋，半篇不能當文字稿（S2-2）。
    static func draft(from data: Data) throws -> String {
        guard let response = try? JSONDecoder().decode(MessagesResponse.self, from: data) else {
            throw Failure.malformedResponse
        }
        switch response.stopReason {
        case nil, "end_turn", "stop_sequence":
            break
        case "refusal":
            throw Failure.refused
        default:
            throw Failure.incomplete
        }
        let draft = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.isEmpty else {
            throw Failure.emptyDraft
        }
        return draft
    }

    static func systemContent(prompt: String, vocabulary: [String]) -> String {
        let words = vocabulary
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var content = prompt
        if !words.isEmpty {
            content += "\n\n專有名詞（這些字要寫對）：" + words.joined(separator: "、")
        }
        return content
    }
}
