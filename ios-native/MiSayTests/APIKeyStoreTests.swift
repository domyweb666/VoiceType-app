@testable import MiSay
import XCTest

/// 片 B1 的六條行為。測試名字用中文寫，米在 CI 紀錄裡看得懂它驗了什麼。
/// 假金鑰刻意長得一看就是假的，而且含中文，不會被 pre-commit 當成真金鑰擋下。
final class APIKeyStoreTests: XCTestCase {
    private let store = APIKeyStore(.claude)
    private let fakeKey = "sk-test-假金鑰-不是真的"
    private let anotherFakeKey = "sk-test-第二把假金鑰"

    override func setUpWithError() throws {
        try store.delete()
    }

    override func tearDownWithError() throws {
        try store.delete()
    }

    func test金鑰存進去讀得回來() throws {
        try store.save(fakeKey)
        XCTAssertEqual(try store.read(), fakeKey)
    }

    func test金鑰開機第一次解鎖後就讀得到() throws {
        try store.save(fakeKey)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: APIKeyStore.Provider.claude.rawValue,
            kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &result), errSecSuccess)
        let attributes = try XCTUnwrap(result as? [String: Any])
        guard let accessible = attributes[kSecAttrAccessible as String] as? String else {
            throw XCTSkip("模擬器沒回報 Keychain 可讀時機，真機才驗得到")
        }
        XCTAssertEqual(accessible, APIKeyStore.accessibility as String)
    }

    func test金鑰存第二次會蓋掉第一次() throws {
        try store.save(fakeKey)
        try store.save(anotherFakeKey)
        XCTAssertEqual(try store.read(), anotherFakeKey)
    }

    func test金鑰刪掉之後讀不到() throws {
        try store.save(fakeKey)
        try store.delete()
        XCTAssertNil(try store.read())
    }

    func test金鑰沒存過時讀到的是沒有金鑰() throws {
        XCTAssertNil(try store.read())
    }

    func test以前存的金鑰_任一把存著才出現_刪掉兩把都沒了() throws {
        let openAIStore = APIKeyStore(.openAI)
        try openAIStore.delete()
        defer { try? openAIStore.delete() }
        var oldKeys = OldAPIKeys()
        oldKeys.reload()
        XCTAssertFalse(oldKeys.isStored)

        try openAIStore.save(anotherFakeKey)
        oldKeys.reload()
        XCTAssertTrue(oldKeys.isStored, "只有 OpenAI 那把")

        try openAIStore.delete()
        try store.save(fakeKey)
        oldKeys.reload()
        XCTAssertTrue(oldKeys.isStored, "只有 Claude 那把")

        try openAIStore.save(anotherFakeKey)
        oldKeys.delete()
        XCTAssertFalse(oldKeys.isStored)
        XCTAssertFalse(oldKeys.deleteFailed)
        XCTAssertNil(try store.read())
        XCTAssertNil(try openAIStore.read())
        oldKeys.reload()
        XCTAssertFalse(oldKeys.isStored)
    }

    func test金鑰存空字串會被拒絕() {
        XCTAssertThrowsError(try store.save("  \n ")) { error in
            XCTAssertEqual(error as? APIKeyStore.Failure, .emptyKey)
        }
    }

    func test金鑰前後空白會被去掉() throws {
        try store.save("  \(fakeKey)\n")
        XCTAssertEqual(try store.read(), fakeKey)
    }
}
