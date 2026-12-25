import Foundation

/// 文字稿頁上，按之前要寫的：免費版標 Plus，訂了的寫要扣幾點、還有幾點。只算字，不碰畫面。
/// 走自己的金鑰、或還沒讀到伺服器的狀態，什麼都不寫、也不擋：付了錢的人不能被當成免費。
struct PlusQuote: Equatable {
    enum Access: Equatable {
        case ownKey
        case unknown
        /// 這個月還能整理幾個字；伺服器剛說要訂閱、狀態卻沒讀到時是 nil。
        case free(leftCharacters: Int?)
        case plus(left: Int)
    }

    /// 清單最上面那一條。
    struct Notice: Equatable {
        let message: String
        var offersPlans = false
    }

    static let plansTitle = "看方案"
    static let plusBadge = "Plus"

    let access: Access
    private let rules: PlusRules?
    private let nextGrant: ServerStatus.Grant?
    private let costs: [PlusCostKey: Int]
    private let dates: PlusDates

    /// `status` 只給這次讀到的。`isRefused` 是伺服器剛說過這筆訂閱（或沒訂閱）不能用。
    /// `costs` 是伺服器算出來跟手機不一樣的點數，以它為準。
    init(
        route: AIRoute,
        status: ServerStatus?,
        hasSubscription: Bool,
        isRefused: Bool = false,
        costs: [PlusCostKey: Int] = [:],
        dates: PlusDates = PlusDates()
    ) {
        access = Self.access(
            route: route,
            status: status,
            hasSubscription: hasSubscription,
            isRefused: isRefused
        )
        rules = status?.rules
        nextGrant = status?.nextGrant
        self.costs = costs
        self.dates = dates
    }

    /// Apple 說有訂、伺服器還說免費：多半是剛買完還沒更新，先不當成免費。
    private static func access(
        route: AIRoute,
        status: ServerStatus?,
        hasSubscription: Bool,
        isRefused: Bool
    ) -> Access {
        guard route == .server else {
            return .ownKey
        }
        if let status, status.isPlus {
            return status.points.map { Access.plus(left: $0.left) } ?? .unknown
        }
        if let status, !hasSubscription || isRefused {
            return .free(leftCharacters: status.free.leftChars)
        }
        return isRefused ? .free(leftCharacters: nil) : .unknown
    }

    var isServer: Bool {
        access != .ownKey
    }

    /// 按了要開付費頁，不送。
    var needsPlan: Bool {
        if case .free = access {
            return true
        }
        return false
    }

    /// 這段字做這件事要扣幾點。`text` 要給真的會送出去的那份。不該寫數字時是 nil，送的時候也就不帶。
    func points(for feature: PlusRules.Feature, text: String) -> Int? {
        guard case .plus = access else {
            return nil
        }
        let characters = DictationStats.countCharacters(text)
        guard characters > 0 else {
            return nil
        }
        let key = PlusCostKey(feature: feature, characters: characters)
        return costs[key] ?? rules?.points(for: feature, text: text)
    }

    /// 「再整理一次」要扣幾點。上次做到一半的接著做，只補差額，算法跟伺服器的 `tidyStep` 一樣。
    func tidyPoints(for text: String, resuming round: TidyRound?) -> Int? {
        guard let round, round.chargedCharacters > 0, case .plus = access else {
            return points(for: .tidy, text: text)
        }
        guard let price = rules?.prices[PlusRules.Feature.tidy.rawValue] else {
            return nil
        }
        let rest = TidyRun(resuming: round, of: text, label: "").rest.joined()
        let paid = round.chargedCharacters
        let total = paid + DictationStats.countCharacters(rest)
        return price.points(forCharacters: total) - price.points(forCharacters: paid)
    }

    /// 點數不夠的那幾列變灰。不知道要幾點就不擋，讓伺服器說。
    func canAfford(_ points: Int?) -> Bool {
        guard case let .plus(left) = access else {
            return true
        }
        return left > 0 && (points ?? 0) <= left
    }

    /// 要訂閱才有的功能，右邊那顆：「Plus」或「4 點」。
    func badge(_ points: Int?, isEach: Bool = false) -> String? {
        guard !needsPlan else {
            return Self.plusBadge
        }
        return points.map { (isEach ? "每項 " : "") + Self.pointsText($0) }
    }

    /// 這一頁上面那條。`costs` 是下面每一列要扣的點數。
    func notice(costs: [Int?]) -> Notice? {
        switch access {
        case .ownKey, .unknown:
            return nil
        case .free:
            return Notice(message: "標 Plus 的要訂閱才能用。", offersPlans: true)
        case let .plus(left):
            let enough = "還有 \(PlusNumber.text(left)) 點。右邊是這篇要扣的點數。"
            return Notice(message: shortage(costs: costs) ?? enough)
        }
    }

    /// 點數不夠、用完時的那句；夠用是 nil。
    func shortage(costs: [Int?]) -> String? {
        guard case let .plus(left) = access, !costs.allSatisfy({ canAfford($0) }) else {
            return nil
        }
        let problem = left > 0 ? "點數不夠" : "點數用完了"
        guard let nextGrant else {
            return problem + "。"
        }
        let day = dates.monthDay(Date(timeIntervalSince1970: nextGrant.at))
        return "\(problem)，\(day)再給 \(PlusNumber.text(nextGrant.points)) 點。"
    }

    /// 免費版「再整理一次」底下那行。
    var monthlyNote: String? {
        guard case let .free(left?) = access else {
            return nil
        }
        return "這個月還能整理 \(PlusNumber.text(left)) 字"
    }

    /// 選了一段字，按之前寫的。
    func passageNote(_ points: Int?) -> String? {
        shortage(costs: [points]) ?? points.map { "這段扣 \(Self.pointsText($0))" }
    }

    /// 讀屏把那顆接在名稱後面一起唸：「知識文章，扣 4 點」「請 AI 看整篇，每項扣 4 點」。
    func spoken(_ title: String, points: Int?, isEach: Bool = false) -> String {
        guard !needsPlan else {
            return "\(title)，\(Self.plusBadge)"
        }
        guard let points else {
            return title
        }
        return "\(title)，\(isEach ? "每項" : "")扣 \(Self.pointsText(points))"
    }

    private static func pointsText(_ points: Int) -> String {
        "\(PlusNumber.text(points)) 點"
    }
}

/// 扣幾點只看做什麼、幾個字。
struct PlusCostKey: Hashable {
    let feature: PlusRules.Feature
    let characters: Int
}
