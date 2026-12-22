import Foundation
import os

/// 只通到 Anthropic（Claude API）的那條線。2026-12-10 米：「文字潤飾編輯換成 Claude API」，
/// 潤飾、改寫、改這段、看整篇、拆篇都走這裡；轉錄改用手機自己的（`AppleTranscriber`），不經過這裡。
/// 做的事跟 `OpenAIClient` 一樣：從 Keychain 拿金鑰帶在請求上、等太久就放棄、把回應分成「可以再試／再試也沒用」。
/// 錯誤沿用 `OpenAIClient.Failure` 那一套分類：畫面上「沒金鑰、金鑰錯、額度用完、忙、沒網路」的說法不用跟著分兩份。
/// 錯誤正文一律不往外帶（安全標準一）。
/// 2026-12-20：使用者沒同意，帶文字的請求在 `send` 就擋下來，畫面與流水不用各擋各的。
struct ClaudeClient {
    typealias Failure = OpenAIClient.Failure

    /// 唯一准連的主機（安全標準三）。
    private static let baseURL = "https://api.anthropic.com"
    /// Messages API 的版本標頭（2026-12 查證）。
    static let apiVersion = "2026-10-21"
    /// 被安全分類擋下時由伺服器換模型再答；請求正文要配 `fallbacks: "default"`。Haiku 的請求不帶。
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    private static let modelListPath = "/v1/models?limit=1000"

    private let session: URLSession
    private let keyStore = APIKeyStore(.claude)
    private let onRegistered: @Sendable () -> Void

    /// 測試用假伺服器時傳自己的 session；App 裡用預設。
    /// `onRegistered` 也只給測試：請求登記好、送出前最後一次看同意之前叫，測得到剛好卡在這中間的收回。
    init(
        session: URLSession = .shared,
        onRegistered: @escaping @Sendable () -> Void = {}
    ) {
        self.session = session
        self.onRegistered = onRegistered
    }

    /// 問 Anthropic「這把金鑰能用嗎」：打不收費的 `GET /v1/models`，成功時正文有 `data` 陣列。
    func verifyAPIKey() async throws {
        _ = try await listModels()
    }

    /// 現在有哪些模型，新的在前。一頁就拿完（官方一頁最多 1000 個）。
    func listModels() async throws -> [ClaudeModel] {
        let data = try await send(
            path: Self.modelListPath,
            method: "GET",
            body: nil,
            contentType: nil,
            timeoutSeconds: OpenAIClient.verifyTimeoutSeconds
        )
        guard let list = try? JSONDecoder().decode(ModelList.self, from: data) else {
            throw Failure.malformedResponse
        }
        return list.data
    }

    /// 帶金鑰送一個請求到 Anthropic，回成功時的正文；失敗一律拋 `Failure`。
    /// 先看金鑰再看同意：沒金鑰的人照舊先聽到金鑰的事。等的時候收回同意，回來的字也不收。
    /// `beta` 有值才帶 `anthropic-beta` 標頭：由送正文的那邊照模型決定（`Polisher.usesFallbacks`）。
    func send(
        path: String,
        method: String,
        body: Data?,
        contentType: String?,
        timeoutSeconds: TimeInterval,
        beta: String? = nil
    ) async throws -> Data {
        guard let apiKey = try keyStore.read() else {
            throw Failure.missingAPIKey
        }
        let needsConsent = !Self.isModelList(path: path, method: method, body: body)
        try Self.checkConsent(needsConsent)
        guard let url = URL(string: Self.baseURL + path) else {
            throw Failure.invalidPath
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeoutSeconds
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        if let beta {
            request.setValue(beta, forHTTPHeaderField: "anthropic-beta")
        }
        if let contentType {
            request.setValue(contentType, forHTTPHeaderField: "content-type")
        }
        request.httpBody = body

        let data: Data
        do {
            data = try await receive(request, needsConsent: needsConsent)
        } catch {
            try Self.checkConsent(needsConsent)
            throw error
        }
        try Self.checkConsent(needsConsent)
        return data
    }

    /// 收回同意時叫：正在路上的文字請求全部取消。問模型清單的不動。
    func cancelTextRequests() async {
        for task in await session.allTasks where Self.isTextRequest(task.originalRequest) {
            task.cancel()
        }
    }

    /// 唯一不用同意的請求：問模型清單（驗證金鑰也是它），不帶使用者的字。其他的、以後新加的，預設都要同意。
    private static func isModelList(path: String, method: String, body: Data?) -> Bool {
        path == modelListPath && method == "GET" && body == nil
    }

    private static func isTextRequest(_ request: URLRequest?) -> Bool {
        guard let address = request?.url?.absoluteString, address.hasPrefix(baseURL) else {
            return false
        }
        return address != baseURL + modelListPath
    }

    private static func checkConsent(_ isNeeded: Bool) throws {
        if isNeeded, AIConsent.stored() != .granted {
            throw Failure.consentRequired
        }
    }

    private func receive(_ request: URLRequest, needsConsent: Bool) async throws -> Data {
        let result: (Data, URLResponse)
        do {
            result = try await exchange(request, needsConsent: needsConsent)
        } catch let error as URLError {
            throw Failure(urlError: error)
        } catch {
            throw Failure.transport(.unknown)
        }

        let (data, response) = result
        guard let http = response as? HTTPURLResponse else {
            throw Failure.malformedResponse
        }
        guard (200 ..< 300).contains(http.statusCode) else {
            throw Self.failure(statusCode: http.statusCode)
        }
        return data
    }

    /// 不用 `session.data(for:)`：它建好請求就馬上送，中間插不進檢查。這裡先建好、登記進 session，
    /// 再看最後一次同意才開始送。收回時先改設定再取消登記過的：看到舊設定的那個請求一定已經登記了，
    /// 會被 `cancelTextRequests` 取消。剩下的空檔只有「開始送」到「被取消」之間，已經上路的字收不回來。
    private func exchange(
        _ request: URLRequest,
        needsConsent: Bool
    ) async throws -> (Data, URLResponse) {
        let slot = OSAllocatedUnfairLock<URLSessionDataTask?>(initialState: nil)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: request) { data, response, error in
                    if let data, let response, error == nil {
                        continuation.resume(returning: (data, response))
                    } else {
                        continuation.resume(throwing: error ?? URLError(.badServerResponse))
                    }
                }
                slot.withLock { $0 = task }
                onRegistered()
                let isWithheld = needsConsent && AIConsent.stored() != .granted
                if isWithheld || Task.isCancelled {
                    task.cancel()
                }
                // 取消過的不會真的送出去；照樣叫一次，上面才一定等得到結果。
                task.resume()
            }
        } onCancel: {
            let task = slot.withLock { $0 }
            task?.cancel()
        }
    }

    /// 照 Anthropic 官方錯誤碼分堆（2026-12 查證）：401、403 金鑰不能用；402 是帳單沒錢，等再久都一樣；
    /// 429 速率太快；5xx 與 529（太忙）稍後再試；其他 4xx 是請求本身有問題。
    static func failure(statusCode: Int) -> Failure {
        switch statusCode {
        case 401, 403:
            .invalidAPIKey(statusCode: statusCode)
        case 402:
            .quotaExhausted
        case 429:
            .rateLimited
        case 500...:
            .serverError(statusCode: statusCode)
        default:
            .rejected(statusCode: statusCode)
        }
    }

    /// `GET /v1/models` 成功時的形狀。
    private struct ModelList: Decodable {
        let data: [ClaudeModel]
    }
}
