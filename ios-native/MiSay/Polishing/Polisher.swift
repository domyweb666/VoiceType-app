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

    let client: ClaudeClient
    let retryBaseDelaySeconds: Double
    let catalog: ModelCatalog
    private let server: YuyinServer
    private let route: () -> AIRoute

    init(
        client: ClaudeClient = ClaudeClient(),
        retryBaseDelaySeconds: Double = Polisher.retryBaseDelaySeconds,
        catalog: ModelCatalog = ModelCatalog(),
        server: YuyinServer = .shared,
        route: @escaping () -> AIRoute = { AIRoute.stored() }
    ) {
        self.client = client
        self.retryBaseDelaySeconds = retryBaseDelaySeconds
        self.catalog = catalog
        self.server = server
        self.route = route
    }

    /// 現在走哪條路。流水開始前看一次，決定要不要先存編號再送。
    var currentRoute: AIRoute {
        route()
    }

    /// 剩多少點數、免費字數，只有伺服器那條有。整理前先看一眼用的：只問一次，不讓整理等它。
    func serverStatus() async throws -> ServerStatus {
        try await server.status(retries: false)
    }

    /// 整理一塊，走芋音伺服器。編號、那一輪、當時的詞彙都在 `request` 裡，先存好再送。
    /// 只給已經知道走 `AIRoute.server` 的地方叫；兩條路都要能走的用下面的 `polish`。
    func tidy(_ request: TidyRequest) async throws -> TidyReply {
        try await server.tidy(request)
    }

    /// 每次送之前現讀走哪條路（`AIRoute`）；`model` 只有自己的金鑰那條用得到，伺服器自己挑。
    /// 伺服器那條在這裡用臨時編號：中斷了接不回來，要接得回來的用 `tidy`。
    /// 自訂詞彙（F2）接在 system 提示詞後面，口語稿永遠只在 user 那一則。
    func polish(
        rawText: String,
        model: String,
        style: PolishStyle,
        vocabulary: [String]
    ) async throws -> String {
        if route() == .server {
            let request = TidyRequest(text: rawText, style: style, vocabulary: vocabulary)
            return try await tidy(request).text
        }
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
    /// `points` 是畫面上寫的點數，下面幾個也是：伺服器算的不同就不做，自己的金鑰那條不看。
    func rewrite(
        text: String,
        kind: RewriteKind,
        model: String,
        vocabulary: [String],
        instruction: String? = nil,
        points: Int? = nil
    ) async throws -> String {
        if route() == .server {
            return try await server.rewrite(
                text: text,
                kind: kind,
                vocabulary: vocabulary,
                instruction: instruction,
                points: points
            )
        }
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
        instruction: String? = nil,
        points: Int? = nil
    ) async throws -> String {
        if route() == .server {
            return try await server.rewritePassage(
                passage,
                kind: kind,
                vocabulary: vocabulary,
                instruction: instruction,
                points: points
            )
        }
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
        vocabulary: [String],
        points: Int? = nil
    ) async throws -> ReviewResult {
        if route() == .server {
            return try await server.review(
                text: text,
                kind: kind,
                vocabulary: vocabulary,
                points: points
            )
        }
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
        vocabulary: [String],
        points: Int? = nil
    ) async throws -> TopicSplit {
        if route() == .server {
            return try await server.splitTopics(text: text, vocabulary: vocabulary, points: points)
        }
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
        if route() == .server {
            return try await server.title(text: opening, vocabulary: vocabulary)
        }
        let content = try await complete(
            system: Self.systemContent(prompt: AutoTitle.prompt, vocabulary: vocabulary),
            user: RewriteKind.userContent(text: opening),
            model: catalog.current(.haiku),
            responseFormat: AutoTitle.responseFormat
        )
        return try AutoTitle.parse(content)
    }
}
