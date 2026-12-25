import Foundation

/// 「再整理一次」「重新轉錄」額度不夠時，框裡接在後面的那句。說法跟伺服器的 `quota` 一樣。
extension TidyShortage {
    /// `rules` 沒讀到就不寫下次給多少。
    func message(rules: PlusRules?, dates: PlusDates = PlusDates()) -> String {
        let left = left ?? 0
        let day = nextAt.map { dates.monthDay($0) }
        switch plan {
        case .free:
            let problem = left > 0
                ? "這週只剩 \(PlusNumber.text(left)) 字可以整理。"
                : "這週的免費整理用完了。"
            guard let day, let rules else {
                return problem
            }
            return problem + Self.freeRefill(on: day, characters: rules.freeWeeklyChars)
        case .plus:
            let problem = left > 0 ? "點數不夠" : "點數用完了"
            guard let day, let rules else {
                return problem + "。"
            }
            return "\(problem)，\(day)再給 \(PlusNumber.text(rules.monthlyPoints)) 點。"
        }
    }

    static func freeRefill(on day: String, characters: Int) -> String {
        "下週一（\(day)）又有 \(PlusNumber.text(characters)) 字。"
    }
}
