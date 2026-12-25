import Foundation

/// `/v1/status` 的 `rules`：付費頁的數字與扣點公式。手機照這裡先算給人看，真的扣以伺服器為準。
struct PlusRules: Codable, Equatable {
    /// 要扣點的功能，rawValue 是 `rules.prices` 的鍵。
    enum Feature: String {
        case tidy
        case rewrite
        case review
        case split
        case passage
    }

    struct Price: Codable, Equatable {
        let base: Int
        let charsPerPoint: Int
        let min: Int

        // swiftlint:disable:next nesting
        enum CodingKeys: String, CodingKey {
            case base, min
            case charsPerPoint = "chars_per_point"
        }

        /// 不足 1 點算 1 點，跟伺服器的 `pointsFor` 同一條公式。
        func points(forCharacters count: Int) -> Int {
            let divisor = Swift.max(charsPerPoint, 1)
            return Swift.max(min, base + (count + divisor - 1) / divisor)
        }
    }

    struct Example: Codable, Equatable {
        let hours: Double
        let rewrites: Int
    }

    let monthlyPoints: Int
    let maxPoints: Int
    let trialPoints: Int
    let trialHours: Double
    let freeWeeklyChars: Int
    let freeMinChars: Int
    let freeWeeklyMinutes: Int
    let charsPerHour: Int
    let pointsPerHour: Int
    let pointsPerRewrite: Int
    let rewriteExampleChars: Int
    let plusExample: Example
    let minPoints: Int
    let maxRewriteChars: Int
    let prices: [String: Price]

    enum CodingKeys: String, CodingKey {
        case prices
        case monthlyPoints = "monthly_points"
        case maxPoints = "max_points"
        case trialPoints = "trial_points"
        case trialHours = "trial_hours"
        case freeWeeklyChars = "free_weekly_chars"
        case freeMinChars = "free_min_chars"
        case freeWeeklyMinutes = "free_weekly_minutes"
        case charsPerHour = "chars_per_hour"
        case pointsPerHour = "points_per_hour"
        case pointsPerRewrite = "points_per_rewrite"
        case rewriteExampleChars = "rewrite_example_chars"
        case plusExample = "plus_example"
        case minPoints = "min_points"
        case maxRewriteChars = "max_rewrite_chars"
    }

    /// 這段字做這件事要扣幾點。字數算法跟伺服器一樣：空白、換行不算。伺服器沒給這項的價目就是 nil。
    func points(for feature: Feature, text: String) -> Int? {
        prices[feature.rawValue]?.points(
            forCharacters: DictationStats.countCharacters(text)
        )
    }
}
