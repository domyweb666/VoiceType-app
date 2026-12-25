import CryptoKit
import DeviceCheck
import Foundation

/// 這支手機的 App Attest。模擬器沒有，測試傳假的。
protocol DeviceAttesting: Sendable {
    var isSupported: Bool { get }
    func generateKey() async throws -> String
    func attestation(keyID: String, challengeHash: Data) async throws -> Data
    func assertion(keyID: String, bodyHash: Data) async throws -> Data
}

struct AppAttestDevice: DeviceAttesting {
    var isSupported: Bool {
        DCAppAttestService.shared.isSupported
    }

    func generateKey() async throws -> String {
        try await DCAppAttestService.shared.generateKey()
    }

    func attestation(keyID: String, challengeHash: Data) async throws -> Data {
        try await DCAppAttestService.shared.attestKey(keyID, clientDataHash: challengeHash)
    }

    func assertion(keyID: String, bodyHash: Data) async throws -> Data {
        try await DCAppAttestService.shared.generateAssertion(keyID, clientDataHash: bodyHash)
    }
}

/// 簽正文；還沒有金鑰就先跟伺服器註冊一把。只准拿著 `SendLine` 的位子時叫：
/// 同時來的幾個請求才只會註冊一把，計數器也才照順序。
struct ServerSigner {
    struct Signature {
        let keyID: String
        let headers: [String: String]
    }

    private static let registerTimeoutSeconds: TimeInterval = 30

    let identity: ServerIdentity
    let device: any DeviceAttesting
    let transport: ServerTransport

    func sign(_ body: Data) async throws -> Signature {
        guard device.isSupported else {
            throw ServerRefusal.deviceUnverified
        }
        let keyID = try await registeredKeyID()
        do {
            return try await signature(of: body, keyID: keyID)
        } catch let error as DCError where Self.isKeyGone(error) {
            // 重裝過：keyId 還在金鑰圈，金鑰本身跟著 App 刪掉了。
            try identity.forgetAttestKeyID(keyID)
            return try await signature(of: body, keyID: registeredKeyID())
        }
    }

    private static func isKeyGone(_ error: DCError) -> Bool {
        error.code == .invalidKey || error.code == .invalidInput
    }

    private func signature(of body: Data, keyID: String) async throws -> Signature {
        let hash = Data(SHA256.hash(data: body))
        let assertion = try await device.assertion(keyID: keyID, bodyHash: hash)
        let headers = ["x-app-key": keyID, "x-app-assertion": assertion.base64EncodedString()]
        return Signature(keyID: keyID, headers: headers)
    }

    /// 註冊成功才存：一把金鑰只能驗一次，半路失敗的留著也不能再用。
    private func registeredKeyID() async throws -> String {
        if let stored = try identity.attestKeyID() {
            return stored
        }
        let keyID = try await device.generateKey()
        let challenge = try await newChallenge()
        // 簽的是那串字的 UTF-8，不先解 base64。
        let hash = Data(SHA256.hash(data: Data(challenge.utf8)))
        let attestation = try await device.attestation(keyID: keyID, challengeHash: hash)
        let form = RegisterForm(
            keyId: keyID,
            attestation: attestation.base64EncodedString(),
            challenge: challenge
        )
        _ = try await post(ServerTransport.registerPath, JSONEncoder().encode(form))
        try identity.saveAttestKeyID(keyID)
        return keyID
    }

    private func newChallenge() async throws -> String {
        let data = try await post(ServerTransport.challengePath, Data("{}".utf8))
        guard let answer = try? JSONDecoder().decode(ChallengeAnswer.self, from: data) else {
            throw OpenAIClient.Failure.malformedResponse
        }
        return answer.challenge
    }

    private func post(_ path: String, _ body: Data) async throws -> Data {
        try await transport.post(
            path,
            body: body,
            timeoutSeconds: Self.registerTimeoutSeconds
        ).accepted()
    }
}

/// 欄位名稱照伺服器。
private struct RegisterForm: Encodable {
    let keyId: String
    let attestation: String
    let challenge: String
}

private struct ChallengeAnswer: Decodable {
    let challenge: String
}
