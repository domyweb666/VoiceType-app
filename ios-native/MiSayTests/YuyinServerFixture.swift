import DeviceCheck
import Foundation
@testable import MiSay
import os
import Security
import XCTest

/// 假的芋音伺服器：照路徑回，每個請求都留著給測試看。一個都不會真的送出去。
final class FakeYuyinServer: URLProtocol {
    enum Reply {
        case http(status: Int, body: String)
        case failure(URLError.Code)
        /// 收了不回，等到被取消。
        case never
    }

    struct Received {
        let path: String
        let body: Data
        let keyID: String?

        var json: [String: Any] {
            let object = try? JSONSerialization.jsonObject(with: body)
            return object as? [String: Any] ?? [:]
        }
    }

    private struct State {
        var received: [Received] = []
        var replies: [String: [Reply]] = [:]
        var onRequest: (@Sendable (String) -> Void)?
    }

    private static let state = OSAllocatedUnfairLock(uncheckedState: State())

    static func reset() {
        state.withLockUnchecked { $0 = State() }
        reply("/v1/attest/challenge", .http(status: 200, body: #"{"ok":true,"challenge":"挑戰"}"#))
        reply("/v1/attest/register", .http(status: 200, body: #"{"ok":true}"#))
    }

    /// 依序回；最後一個會一直用。
    static func reply(_ path: String, _ replies: Reply...) {
        state.withLockUnchecked { $0.replies[path] = replies }
    }

    /// 收到請求、還沒回答的那一刻要做的事。
    static func onRequest(_ action: @escaping @Sendable (String) -> Void) {
        state.withLockUnchecked { $0.onRequest = action }
    }

    static func received(_ path: String) -> [Received] {
        state.withLockUnchecked { $0.received }.filter { $0.path == path }
    }

    static var receivedCount: Int {
        state.withLockUnchecked { $0.received.count }
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeYuyinServer.self]
        return URLSession(configuration: configuration)
    }

    override static func canInit(with _: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let path = request.url?.path() ?? ""
        let received = Received(
            path: path,
            body: FakeOpenAIServer.body(of: request) ?? Data(),
            keyID: request.value(forHTTPHeaderField: "x-app-key")
        )
        let (reply, action) = Self.state.withLockUnchecked { state in
            state.received.append(received)
            var replies = state.replies[path] ?? []
            let reply = replies.first ?? .failure(.unsupportedURL)
            if replies.count > 1 {
                replies.removeFirst()
                state.replies[path] = replies
            }
            return (reply, state.onRequest)
        }
        action?(path)
        answer(reply)
    }

    private func answer(_ reply: Reply) {
        switch reply {
        case let .http(status, body):
            let response = request.url.flatMap {
                HTTPURLResponse(url: $0, statusCode: status, httpVersion: nil, headerFields: nil)
            }
            guard let response else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        case let .failure(code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .never:
            break
        }
    }

    override func stopLoading() {}
}

/// 假的 App Attest：每產生一把就是 key-1、key-2…。
final class FakeAttestDevice: DeviceAttesting {
    private struct State {
        var generated = 0
        var goneKeys: Set<String> = []
        var attestFailures: [DCError.Code] = []
    }

    let isSupported: Bool
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(isSupported: Bool = true) {
        self.isSupported = isSupported
    }

    var generatedCount: Int {
        state.withLock { $0.generated }
    }

    /// 這把之後簽不了，像重裝過。
    func lose(_ keyID: String) {
        state.withLock { _ = $0.goneKeys.insert(keyID) }
    }

    /// 之後幾次驗證依序這樣失敗，用完就會成功。
    func failAttestation(_ codes: [DCError.Code]) {
        state.withLock { $0.attestFailures = codes }
    }

    func generateKey() async throws -> String {
        state.withLock { state in
            state.generated += 1
            return "key-\(state.generated)"
        }
    }

    func attestation(keyID: String, challengeHash _: Data) async throws -> Data {
        let failure = state.withLock { state in
            state.attestFailures.isEmpty ? nil : state.attestFailures.removeFirst()
        }
        if let failure {
            throw DCError(failure)
        }
        return Data(keyID.utf8)
    }

    func assertion(keyID: String, bodyHash: Data) async throws -> Data {
        if state.withLock({ $0.goneKeys.contains(keyID) }) {
            throw DCError(.invalidKey)
        }
        return bodyHash
    }
}

/// 假的訂閱：`refresh` 之後換成 `fresh`。
final class FakePurchase: Sendable {
    private struct State {
        var jws: String?
        var fresh: String?
        var refreshCount = 0
    }

    private let hasAnswer: Bool
    private let state: OSAllocatedUnfairLock<State>

    /// `hasAnswer` 是 false：Apple 還沒回答有沒有買。
    init(jws: String? = nil, fresh: String? = nil, hasAnswer: Bool = true) {
        self.hasAnswer = hasAnswer
        state = OSAllocatedUnfairLock(initialState: State(jws: jws, fresh: fresh))
    }

    var refreshCount: Int {
        state.withLock { $0.refreshCount }
    }

    func purchase(spent: @escaping @Sendable () async -> Void = {}) -> ServerPurchase {
        ServerPurchase(
            ready: {},
            hasAnswer: { self.hasAnswer },
            current: { self.state.withLock { $0.jws } },
            refresh: {
                self.state.withLock { state in
                    state.jws = state.fresh
                    state.refreshCount += 1
                }
            },
            spent: spent
        )
    }
}

/// 組一個不碰真伺服器、真訂閱、真帳號的 `YuyinServer`。只准在模擬器跑：會改 App 的同意設定。
enum YuyinFixture {
    static let service = "org.domyweb.misay.tests.server"
    static let suiteName = "YuyinServerTests"

    static func setUp() {
        FakeYuyinServer.reset()
        clearStored()
        AppSettings.shared.grantAIConsent()
    }

    static func tearDown() {
        FakeYuyinServer.reset()
        clearStored()
        AppSettings.shared.resetAIConsent()
    }

    static func server(
        session: URLSession = FakeYuyinServer.session(),
        device: FakeAttestDevice = FakeAttestDevice(),
        purchase: ServerPurchase = FakePurchase().purchase(),
        onRegistered: @escaping @Sendable () -> Void = {}
    ) throws -> YuyinServer {
        try YuyinServer(
            transport: ServerTransport(session: session, onRegistered: onRegistered),
            identity: ServerIdentity(service: service),
            device: device,
            purchase: purchase,
            openRequests: OpenServerRequests(defaults: defaults()),
            pace: ServerPace(retryBaseSeconds: 0.01, busySeconds: 0.01)
        )
    }

    static func defaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    static func refusal(_ code: String, extra: String = "") -> String {
        #"{"ok":false,"error":"\#(code)","message":"伺服器的話"\#(extra)}"#
    }

    private static func clearStored() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        _ = SecItemDelete(query as CFDictionary)
    }
}
