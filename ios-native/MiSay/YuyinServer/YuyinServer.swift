import DeviceCheck
import Foundation

/// 芋音伺服器：Claude 的金鑰與提示詞都在那邊，手機只送字（2026-12-25 米：「照計畫做完」）。
/// 這裡管一個請求從排隊、簽名、送出到重送；各功能送什麼在 `YuyinServer+Features`。
/// 失敗一律拋 `OpenAIClient.Failure`，伺服器自己的說法包在 `.server`。
/// 使用者的字、交易、帳號、金鑰編號都不進紀錄，只記狀態碼與代碼。
struct YuyinServer {
    typealias Failure = OpenAIClient.Failure

    /// 一定要共用這一個：排隊與時間補正記在裡面，各開各的，簽章的計數器會亂掉。
    static let shared = YuyinServer()

    let openRequests: OpenServerRequests
    let purchase: ServerPurchase

    private let transport: ServerTransport
    private let identity: ServerIdentity
    private let signer: ServerSigner
    private let pace: ServerPace
    private let line = SendLine()
    private let clock = ServerClock()

    /// 參數都只給測試換，App 裡用 `shared`。
    init(
        transport: ServerTransport = ServerTransport(),
        identity: ServerIdentity = ServerIdentity(),
        device: any DeviceAttesting = AppAttestDevice(),
        purchase: ServerPurchase = .live,
        openRequests: OpenServerRequests = OpenServerRequests(),
        pace: ServerPace = .standard
    ) {
        self.transport = transport
        self.identity = identity
        self.purchase = purchase
        self.openRequests = openRequests
        self.pace = pace
        signer = ServerSigner(identity: identity, device: device, transport: transport)
    }

    /// 收回同意時叫（`AppSettings.withholdAIConsent`）。還在排隊、等著重送的，輪到時會自己停。
    func cancelTextRequests() async {
        await transport.cancelTextRequests()
    }

    /// 送到成功或不該再送為止，回成功的正文。等的時候收回同意，回來的字也不收。
    /// `body` 每次送都重叫一次：時間、交易會變，內容不變。`retries` 是 false 就只送一次。
    func send(
        _ path: String,
        timeoutSeconds: TimeInterval = OpenAIClient.requestTimeoutSeconds,
        retries: Bool = true,
        body: (ServerStamp) throws -> Data
    ) async throws -> Data {
        try ServerTransport.checkConsent(for: path)
        let data: Data
        do {
            await purchase.ready()
            data = try await sendRetrying(
                path,
                timeoutSeconds: timeoutSeconds,
                retries: retries,
                body: body
            )
        } catch {
            try ServerTransport.checkConsent(for: path)
            throw Self.failure(from: error)
        }
        try ServerTransport.checkConsent(for: path)
        return data
    }

    private func sendRetrying(
        _ path: String,
        timeoutSeconds: TimeInterval,
        retries: Bool,
        body: (ServerStamp) throws -> Data
    ) async throws -> Data {
        var retry = ServerRetry(pace: pace)
        // 先問回答過沒，再拿交易：倒過來的話，中間剛好回答了，會把沒帶交易的當成真的沒買。
        let hasAnswer = await purchase.hasAnswer()
        var jws = await purchase.current()
        while true {
            let step: ServerRetry.Step
            let problem: Error
            var usedKeyID: String?
            do {
                return try await attempt(path, timeoutSeconds: timeoutSeconds) { seconds, account in
                    try body(ServerStamp(seconds: seconds, account: account, jws: jws))
                }
            } catch let refused as RefusedReply {
                step = retry.after(refused, mayBePaid: jws != nil || !hasAnswer)
                problem = refused
                usedKeyID = refused.keyID
            } catch let lost where Self.isTemporary(lost) {
                step = retry.afterLost()
                problem = lost
            }
            Self.log(problem, path: path, isLast: step == .stop || !retries)
            guard retries, try await prepare(step, usedKeyID: usedKeyID, jws: &jws) else {
                throw problem
            }
        }
    }

    /// 把再送之前該做的做完，回要不要再送。
    private func prepare(
        _ step: ServerRetry.Step,
        usedKeyID: String?,
        jws: inout String?
    ) async throws -> Bool {
        switch step {
        case .stop:
            return false
        case .resend:
            break
        case let .wait(seconds):
            try await Task.sleep(for: .seconds(seconds))
        case let .fixClock(serverSeconds):
            clock.correct(serverSeconds: serverSeconds)
        case .newKey:
            if let usedKeyID {
                try identity.forgetAttestKeyID(usedKeyID)
            }
        case .checkPurchase:
            await purchase.refresh()
            let fresh = await purchase.current()
            guard let fresh, fresh != jws else {
                return false
            }
            jws = fresh
        }
        return true
    }

    /// 排隊、組正文、簽名、送出。簽的與送的一定要是同一份 `Data`。
    private func attempt(
        _ path: String,
        timeoutSeconds: TimeInterval,
        body: (_ seconds: Int, _ account: String) throws -> Data
    ) async throws -> Data {
        let turn = try await line.enter()
        defer { turn.end() }
        // 排隊可能等很久：輪到了先看同意還在不在，也才看時間。
        try ServerTransport.checkConsent(for: path)
        try Task.checkCancellation()
        let sealed = try body(clock.seconds(), identity.account())
        let signature = try await signer.sign(sealed)
        let reply = try await transport.post(
            path,
            body: sealed,
            headers: signature.headers,
            timeoutSeconds: timeoutSeconds,
            turn: turn
        )
        do {
            return try reply.accepted()
        } catch let refused as RefusedReply {
            var signed = refused
            signed.keyID = signature.keyID
            throw signed
        }
    }

    /// 沒收到回覆、金鑰圈一時讀不到、Apple 的驗證一時連不上：隔幾秒再試。
    private static func isTemporary(_ error: Error) -> Bool {
        switch error {
        case let failure as Failure:
            failure.isRetryable
        case let refused as DCError:
            refused.code == .serverUnavailable
        default:
            error is ServerIdentity.Failure
        }
    }

    /// 剩下的是 App Attest 出錯：這支手機證明不了自己，倒向不送。
    static func failure(from error: Error) -> Failure {
        switch error {
        case let failure as Failure:
            failure
        case let refused as RefusedReply:
            refused.failure
        case let refusal as ServerRefusal:
            .server(refusal)
        case is CancellationError:
            .transport(.cancelled)
        case _ where isTemporary(error):
            .server(.deviceUnavailable)
        default:
            .server(.deviceUnverified)
        }
    }

    private static func log(_ problem: Error, path: String, isLast: Bool) {
        let refused = problem as? RefusedReply
        let reason = refused?.code ?? "\(failure(from: problem))"
        let ending = isLast ? "不再送" : "再試"
        DiagnosticLog.shared.record("芋音伺服器 \(path) 沒成功，\(ending)：\(reason)")
    }
}
