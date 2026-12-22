@testable import MiSay
import XCTest

/// 更新提示：版本號怎麼比、查詢網址長怎樣、App Store 回來的東西怎麼讀。
final class UpdateNoticeLookupTests: XCTestCase {
    private let url = URL(string: "https://itunes.apple.com/lookup")

    private func version(_ text: String) throws -> AppVersion {
        try XCTUnwrap(AppVersion(text), text)
    }

    private func listing(_ json: String, status: Int = 200) throws -> StoreLookup.Listing? {
        let response = try XCTUnwrap(HTTPURLResponse(
            url: XCTUnwrap(url),
            statusCode: status,
            httpVersion: nil,
            headerFields: nil
        ))
        return try StoreLookup.listing(from: Data(json.utf8), response: response, country: "tw")
    }

    func test版本號逐段比數字() throws {
        XCTAssertGreaterThan(try version("1.10"), try version("1.9"))
        XCTAssertGreaterThan(try version("1.2.1"), try version("1.2"))
        XCTAssertGreaterThan(try version("2.0"), try version("1.99"))
        XCTAssertGreaterThan(try version("0.3.2"), try version("0.0.0"))
        XCTAssertEqual(try version("1.2"), try version("1.2.0"))
        XCTAssertFalse(try version("1.2") < version("1.2.0"))
    }

    func test版本號有一段不是數字就比不了() {
        for text in ["", "1.", "1..2", "1.2b", "v1.2", "1.-2", "1.+2"] {
            XCTAssertNil(AppVersion(text), text)
        }
    }

    func test模擬用的下一版比現在新() throws {
        XCTAssertEqual(AppVersion.next(after: "0.3.9"), "0.3.10")
        XCTAssertGreaterThan(try version(AppVersion.next(after: "0.3.9")), try version("0.3.9"))
    }

    func test查詢網址只帶bundleID和國家() throws {
        let request = try XCTUnwrap(
            StoreLookup.request(bundleID: "org.domyweb.misay", country: "tw")
        )
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://itunes.apple.com/lookup?bundleId=org.domyweb.misay&country=tw"
        )
        XCTAssertEqual(request.timeoutInterval, StoreLookup.timeoutSeconds)
    }

    func test查到的版本和商店頁() throws {
        let found = try listing("""
        {"resultCount":1,"results":[{"version":"1.3.0","trackId":42,
        "trackViewUrl":"https://apps.apple.com/tw/app/yuyin/id42?uo=4"}]}
        """)
        XCTAssertEqual(found?.version, "1.3.0")
        XCTAssertEqual(
            found?.storeURL.absoluteString,
            "https://apps.apple.com/tw/app/yuyin/id42?uo=4"
        )
    }

    func test還沒上架就是沒有() throws {
        XCTAssertNil(try listing(#"{"resultCount":0,"results":[]}"#))
    }

    func test商店頁沒給或不是Apple的就用編號組() throws {
        let expected = "https://apps.apple.com/tw/app/id42"
        let missing = #"{"resultCount":1,"results":[{"version":"1.3.0","trackId":42}]}"#
        XCTAssertEqual(try listing(missing)?.storeURL.absoluteString, expected)
        let foreign = """
        {"resultCount":1,"results":[{"version":"1.3.0","trackId":42,
        "trackViewUrl":"https://example.com/app"}]}
        """
        XCTAssertEqual(try listing(foreign)?.storeURL.absoluteString, expected)
    }

    func test回應不對就丟錯() {
        XCTAssertThrowsError(try listing(#"{"resultCount":0,"results":[]}"#, status: 503)) {
            XCTAssertEqual($0 as? StoreLookup.Failure, .badStatus)
        }
        XCTAssertThrowsError(try listing("<html></html>")) {
            XCTAssertEqual($0 as? StoreLookup.Failure, .badResponse)
        }
        let nowhere = #"{"resultCount":1,"results":[{"version":"1.3.0"}]}"#
        XCTAssertThrowsError(try listing(nowhere)) {
            XCTAssertEqual($0 as? StoreLookup.Failure, .badResponse)
        }
    }

    func test測試區只認TestFlight的收據() {
        let folder = URL(fileURLWithPath: "/StoreKit")
        XCTAssertTrue(TestBuild.isSandbox(receiptURL: folder.appending(path: "sandboxReceipt")))
        XCTAssertFalse(TestBuild.isSandbox(receiptURL: folder.appending(path: "receipt")))
        XCTAssertFalse(TestBuild.isSandbox(receiptURL: nil))
    }
}
