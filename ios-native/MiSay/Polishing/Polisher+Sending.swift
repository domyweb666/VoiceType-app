import Foundation

/// 自己的金鑰那條怎麼送出、怎麼收回來（`AIRoute.ownKey`）。伺服器那條在 `YuyinServer`。
extension Polisher {
    /// 潤飾、改寫、看整篇、拆篇、取標題共用。模型退役了、或新版不收這種請求，就換同一系的另一版再送，
    /// 換了真的成功才記下來（`ModelCatalog`）。
    func complete(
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
