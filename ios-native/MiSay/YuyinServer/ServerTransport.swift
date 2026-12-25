import Foundation
import os

/// 芋音伺服器回來的東西，還沒看是不是成功。
struct ServerReply {
    private static let successStatuses = 200 ..< 300

    let statusCode: Int
    let data: Data

    /// 成功的正文；不是 2xx 就拋 `RefusedReply`。
    func accepted() throws -> Data {
        guard Self.successStatuses.contains(statusCode) else {
            throw RefusedReply(statusCode: statusCode, data: data)
        }
        return data
    }
}

/// 只通到芋音伺服器的那條線：送一次、收一次。要不要再送、簽名、排隊都不在這裡。
/// 同意擋在這裡，跟 `ClaudeClient` 同一套：除了下面那幾條，沒同意就送不出去。
struct ServerTransport {
    typealias Failure = OpenAIClient.Failure

    static let statusPath = "/v1/status"
    static let challengePath = "/v1/attest/challenge"
    static let registerPath = "/v1/attest/register"

    /// 唯一准連的主機（安全標準三）。
    private static let baseURL = "https://yuyin-api.domyweb.org"
    /// 不帶使用者的字，不用同意。其他的、以後新加的，預設都要。
    private static let consentFreePaths = [statusPath, challengePath, registerPath]

    private let session: URLSession
    private let onRegistered: @Sendable () -> Void

    /// `onRegistered` 只給測試：請求登記好、送出前最後一次看同意之前叫（同 `ClaudeClient`）。
    init(
        session: URLSession = .shared,
        onRegistered: @escaping @Sendable () -> Void = {}
    ) {
        self.session = session
        self.onRegistered = onRegistered
    }

    static func checkConsent(for path: String) throws {
        if isWithheld(path) {
            throw Failure.consentRequired
        }
    }

    /// `turn` 是排隊的位子，正文送完就放掉；沒送成的由拿著位子的人放。
    func post(
        _ path: String,
        body: Data,
        headers: [String: String] = [:],
        timeoutSeconds: TimeInterval,
        turn: SendTurn? = nil
    ) async throws -> ServerReply {
        guard let url = URL(string: Self.baseURL + path) else {
            throw Failure.invalidPath
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.httpBody = body

        let watch = turn.map { UploadWatch(bodyBytes: Int64(body.count), turn: $0) }
        let result: (Data, URLResponse)
        do {
            result = try await exchange(request, path: path, watch: watch)
        } catch let error as URLError {
            throw Failure(urlError: error)
        } catch {
            throw Failure.transport(.unknown)
        }
        watch?.release(.replied)
        let (data, response) = result
        guard let http = response as? HTTPURLResponse else {
            throw Failure.malformedResponse
        }
        return ServerReply(statusCode: http.statusCode, data: data)
    }

    /// 收回同意時叫：正在路上的文字請求全部取消。問點數、註冊的不動。
    func cancelTextRequests() async {
        for task in await session.allTasks where Self.isTextRequest(task.originalRequest) {
            task.cancel()
        }
    }

    private static func isWithheld(_ path: String) -> Bool {
        !consentFreePaths.contains(path) && AIConsent.stored() != .granted
    }

    private static func isTextRequest(_ request: URLRequest?) -> Bool {
        guard let address = request?.url?.absoluteString, address.hasPrefix(baseURL) else {
            return false
        }
        return !consentFreePaths.contains(String(address.dropFirst(baseURL.count)))
    }

    /// 先建好、登記進 session，再看最後一次同意才開始送。理由寫在 `ClaudeClient.exchange`。
    private func exchange(
        _ request: URLRequest,
        path: String,
        watch: UploadWatch?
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
                task.delegate = watch
                slot.withLock { $0 = task }
                onRegistered()
                if Self.isWithheld(path) || Task.isCancelled {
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
}

/// 看著正文送到哪了，送完就讓下一個進來簽名。
final class UploadWatch: NSObject, URLSessionTaskDelegate, Sendable {
    /// 寫進診斷紀錄：真機上要是每次都是「收到回覆」，就是系統沒有回報送到哪，後面的都在白等。
    enum Reason: String {
        case uploaded = "正文送完"
        case replied = "收到回覆"
    }

    private let bodyBytes: Int64
    private let turn: SendTurn
    private let startedAt = Date()

    init(bodyBytes: Int64, turn: SendTurn) {
        self.bodyBytes = bodyBytes
        self.turn = turn
    }

    func urlSession(
        _: URLSession,
        task _: URLSessionTask,
        didSendBodyData _: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend _: Int64
    ) {
        if totalBytesSent >= bodyBytes {
            release(.uploaded)
        }
    }

    func release(_ reason: Reason) {
        guard turn.end() else {
            return
        }
        let waited = Int(Date().timeIntervalSince(startedAt))
        DiagnosticLog.shared.record("芋音伺服器放下一個進來：\(reason.rawValue)，等了 \(waited) 秒")
    }
}
