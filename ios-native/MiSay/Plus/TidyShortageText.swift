import Foundation

/// 錄完額度不夠時，結果畫面寫什麼（說明.md「點數不夠、按到寫作功能」）。只組字，不碰畫面。
/// 哪個數字、日期沒讀到，那句就不寫。
struct TidyShortageText: Equatable {
    let title: String
    let lead: String
    /// 什麼時候又有得用。
    let refill: String?
    let openTitle: String
    let offersPlans: Bool

    init(_ shortage: TidyShortage, status: ServerStatus?, dates: PlusDates = PlusDates()) {
        let isUntouched = shortage.tidiedCharacters <= 0
        let kept = Self.kept(shortage, isUntouched: isUntouched)
        let day = shortage.nextAt.map { dates.monthDay($0) }
        switch shortage.plan {
        case .plus:
            title = "點數不夠整理這篇"
            lead = kept + Self.cost(shortage)
            refill = Self.plusRefill(on: day, status: status)
            openTitle = isUntouched ? "打開口語稿" : "打開這篇"
            offersPlans = false
        case .free:
            title = "這個月的免費整理用完了"
            lead = kept
            refill = Self.freeRefill(on: day, status: status)
            openTitle = "打開這篇"
            offersPlans = true
        }
    }

    private static func kept(_ shortage: TidyShortage, isUntouched: Bool) -> String {
        guard !isUntouched else {
            return "錄音轉的字都在，這篇先留口語稿。"
        }
        let done = PlusNumber.text(shortage.tidiedCharacters)
        let rest = PlusNumber.text(shortage.untidiedCharacters)
        return "錄音轉的字都在。前 \(done) 字整理好了，後面約 \(rest) 字先留口語稿。"
    }

    private static func cost(_ shortage: TidyShortage) -> String {
        guard let need = shortage.need, let left = shortage.left else {
            return ""
        }
        return "整理要 \(PlusNumber.text(need)) 點，現在有 \(PlusNumber.text(left)) 點。"
    }

    private static func plusRefill(on day: String?, status: ServerStatus?) -> String? {
        guard let day, let status else {
            return nil
        }
        let points = status.nextGrant?.points ?? status.rules.monthlyPoints
        return "\(day)再給 \(PlusNumber.text(points)) 點。到時候打開這篇，按「整理這篇」就好。"
    }

    private static func freeRefill(on day: String?, status: ServerStatus?) -> String? {
        guard let day, let status else {
            return nil
        }
        return TidyShortage.freeRefill(on: day, characters: status.rules.freeMonthlyChars)
    }
}
