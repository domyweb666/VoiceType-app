import Foundation

/// 問 App Store 現在上架的是哪一版（iTunes Lookup API）。只帶 bundle id 和國家，不帶任何使用者資料。
enum StoreLookup {
    struct Listing: Equatable {
        let version: String
        let storeURL: URL
    }

    enum Failure: Error, Equatable {
        case badStatus
        case badResponse
    }

    typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let timeoutSeconds: TimeInterval = 10
    private static let successStatus = 200
    private static let storeHost = "apps.apple.com"
    /// 舊網址還會回 itunes 那個主機；其他主機一律不開。
    private static let allowedHosts: Set<String> = [storeHost, "itunes.apple.com"]

    /// 不留 cookie、不留快取的連線。
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeoutSeconds
        configuration.timeoutIntervalForResource = timeoutSeconds
        return URLSession(configuration: configuration)
    }()

    static let fetch: Fetch = { request in
        try await session.data(for: request)
    }

    static func request(bundleID: String, country: String) -> URLRequest? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/lookup"
        components.queryItems = [
            URLQueryItem(name: "bundleId", value: bundleID),
            URLQueryItem(name: "country", value: country),
        ]
        return components.url.map { url in
            URLRequest(
                url: url,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: timeoutSeconds
            )
        }
    }

    /// 這一區還沒上架（`resultCount` 是 0）回 nil；狀態碼或內容不對就丟錯。
    static func listing(
        from data: Data,
        response: URLResponse,
        country: String
    ) throws -> Listing? {
        guard (response as? HTTPURLResponse)?.statusCode == successStatus else {
            throw Failure.badStatus
        }
        let answer: LookupAnswer
        do {
            answer = try JSONDecoder().decode(LookupAnswer.self, from: data)
        } catch {
            throw Failure.badResponse
        }
        guard answer.resultCount > 0, let result = answer.results.first else {
            return nil
        }
        guard let storeURL = storePage(for: result, country: country) else {
            throw Failure.badResponse
        }
        return Listing(version: result.version, storeURL: storeURL)
    }

    /// 「模擬有新版本」還沒有真的商店頁可以去，打開 App Store 就好。
    static func storefrontURL(country: String) -> URL? {
        var components = URLComponents()
        components.scheme = "itms-apps"
        components.host = storeHost
        components.path = "/" + country
        return components.url
    }

    private static func storePage(for result: LookupResult, country: String) -> URL? {
        if let text = result.trackViewUrl, let url = URL(string: text), isStorePage(url) {
            return url
        }
        guard let trackId = result.trackId else {
            return nil
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = storeHost
        components.path = "/\(country)/app/id\(trackId)"
        return components.url
    }

    private static func isStorePage(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host() else {
            return false
        }
        return allowedHosts.contains(host)
    }
}

/// 回應裡用得到的欄位，名字照 Apple 的。
private struct LookupAnswer: Decodable {
    let resultCount: Int
    let results: [LookupResult]
}

private struct LookupResult: Decodable {
    let version: String
    let trackViewUrl: String?
    let trackId: Int?
}
