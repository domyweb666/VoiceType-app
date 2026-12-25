import Foundation

/// 每個功能送什麼、回來怎麼解。提示詞都在伺服器，這裡一個字都不帶。
extension YuyinServer {
    private enum Path {
        static let tidy = "/v1/tidy"
        static let title = "/v1/title"
        static let rewrite = "/v1/rewrite"
        static let review = "/v1/review"
        static let split = "/v1/split"
        static let passage = "/v1/passage"
    }

    /// 只問數字，不叫 AI。
    private static let statusTimeoutSeconds: TimeInterval = 10

    /// 付費頁、設定頁要的數字。不帶使用者的字，沒同意也能問。
    func status(retries: Bool = true) async throws -> ServerStatus {
        let data = try await send(
            ServerTransport.statusPath,
            timeoutSeconds: Self.statusTimeoutSeconds,
            retries: retries
        ) { stamp in
            try Self.encoded(StatusContent(), stamp: stamp)
        }
        guard let status = try? JSONDecoder().decode(ServerStatus.self, from: data) else {
            throw Failure.malformedResponse
        }
        return status
    }

    /// 整理一塊。編號由外面給、送之前先存好（`TidyRequest`）；重送要拿同一份。
    func tidy(_ request: TidyRequest) async throws -> TidyReply {
        let content = TidyContent(
            style: request.style,
            text: request.text,
            batchID: request.batchID,
            vocabulary: request.vocabulary
        )
        let data = try await send(Path.tidy) { stamp in
            try Self.encoded(content, stamp: stamp, requestID: request.requestID)
        }
        noteSpent()
        let text = try Self.text(from: data)
        guard let charge = try? JSONDecoder().decode(ServerCharge.self, from: data) else {
            throw Polisher.Failure.malformedResponse
        }
        return TidyReply(text: text, charge: charge)
    }

    /// 取標題不扣點，自動做、不是使用者按的，所以編號不留。
    func title(text: String, vocabulary: [String]) async throws -> String {
        let content = TitleContent(text: text, vocabulary: ServerVocabulary.cleaned(vocabulary))
        let requestID = UUID()
        let data = try await send(Path.title) { stamp in
            try Self.encoded(content, stamp: stamp, requestID: requestID)
        }
        return try AutoTitle.parse(Self.string(from: data))
    }

    func rewrite(
        text: String,
        kind: RewriteKind,
        vocabulary: [String],
        instruction: String?,
        points: Int?
    ) async throws -> String {
        let content = RewriteContent(
            kind: kind.rawValue,
            text: text,
            instruction: instruction.flatMap(RewriteKind.cleanedInstruction),
            vocabulary: ServerVocabulary.cleaned(vocabulary)
        )
        return try await run(
            Path.rewrite,
            content: content,
            points: points,
            timeoutSeconds: RewriteKind.requestTimeoutSeconds,
            parse: Self.text
        )
    }

    func review(
        text: String,
        kind: ReviewKind,
        vocabulary: [String],
        points: Int?
    ) async throws -> ReviewResult {
        let content = ReviewContent(
            kind: kind.rawValue,
            text: text,
            vocabulary: ServerVocabulary.cleaned(vocabulary)
        )
        return try await run(Path.review, content: content, points: points) { data in
            try ReviewResult.parse(Self.string(from: data), kind: kind)
        }
    }

    /// 只送切好的字串，段號由伺服器編；正文照樣從原稿接回來。
    func splitTopics(text: String, vocabulary: [String], points: Int?) async throws -> TopicSplit {
        let units = TopicUnits.cut(text)
        let content = SplitContent(
            units: units.map(\.text),
            vocabulary: ServerVocabulary.cleaned(vocabulary)
        )
        return try await run(Path.split, content: content, points: points) { data in
            try TopicSplit.parse(Self.string(from: data), units: units)
        }
    }

    func rewritePassage(
        _ passage: PassageContext,
        kind: PassageRewriteKind,
        vocabulary: [String],
        instruction: String?,
        points: Int?
    ) async throws -> String {
        let content = PassageContent(
            kind: kind.rawValue,
            text: passage.text,
            before: passage.before.isEmpty ? nil : passage.before,
            after: passage.after.isEmpty ? nil : passage.after,
            instruction: instruction.flatMap(RewriteKind.cleanedInstruction),
            vocabulary: ServerVocabulary.cleaned(vocabulary)
        )
        return try await run(Path.passage, content: content, points: points, parse: Self.text)
    }
}

// MARK: - 共用

extension YuyinServer {
    /// 自己按的功能：同樣的內容沿用同一個編號，解得出結果才刪。
    private func run<Output>(
        _ path: String,
        content: some Encodable,
        points: Int?,
        timeoutSeconds: TimeInterval = OpenAIClient.requestTimeoutSeconds,
        parse: (Data) throws -> Output
    ) async throws -> Output {
        guard let fingerprint = try? OpenServerRequests.fingerprint(path: path, content: content)
        else {
            throw Failure.malformedResponse
        }
        let requestID = openRequests.requestID(for: fingerprint)
        let data: Data
        do {
            data = try await send(path, timeoutSeconds: timeoutSeconds) { stamp in
                try Self.encoded(content, stamp: stamp, requestID: requestID, points: points)
            }
        } catch let failure as Failure {
            if case let .server(refusal) = failure, refusal.needsNewRequestID {
                openRequests.remove(fingerprint, requestID: requestID)
            }
            throw failure
        }
        noteSpent()
        let output = try parse(data)
        openRequests.remove(fingerprint, requestID: requestID)
        return output
    }

    /// 另外開一個去問，這次的結果不等它，它失敗也不影響。
    private func noteSpent() {
        let reload = purchase.spent
        Task { await reload() }
    }

    private static func encoded(
        _ content: some Encodable,
        stamp: ServerStamp,
        requestID: UUID? = nil,
        points: Int? = nil
    ) throws -> Data {
        let payload = ServerPayload(
            content: content,
            stamp: stamp,
            requestID: requestID,
            points: points
        )
        return try JSONEncoder().encode(payload)
    }

    private static func string(from data: Data) throws -> String {
        guard let content = String(data: data, encoding: .utf8) else {
            throw Polisher.Failure.malformedResponse
        }
        return content
    }

    /// 空的不能當文字稿，跟自己金鑰那條一樣算失敗。
    private static func text(from data: Data) throws -> String {
        guard let answer = try? JSONDecoder().decode(TextAnswer.self, from: data) else {
            throw Polisher.Failure.malformedResponse
        }
        let text = answer.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw Polisher.Failure.emptyDraft
        }
        return text
    }
}

private struct TextAnswer: Decodable {
    let text: String
}
