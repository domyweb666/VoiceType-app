import Foundation

/// 比較表的內容：免費版和 Plus 差在哪。數字全部從伺服器的 `rules` 來。
/// 沒讀到 `rules` 時，要數字的那幾格是 `unknown`，不放假數字。
struct PlusComparison: Equatable {
    struct Cell: Equatable {
        static let unknown = Cell(text: "—", spoken: PlusStatusText.offlineNote)
        static let unlimited = Cell(text: "不限")
        static let notIncluded = Cell(text: "沒有")

        let text: String
        var note: String?
        /// 讀屏唸的跟畫面不一樣時才有。
        var spoken: String?

        var spokenText: String {
            spoken ?? [text, note].compactMap(\.self).joined(separator: "，")
        }
    }

    struct Row: Equatable, Identifiable {
        /// 一列可以有好幾個功能，畫面上一行一個。
        let features: [String]
        var note: String?
        let free: Cell
        let plus: Cell

        var id: String {
            spokenFeature
        }

        var spokenFeature: String {
            features.joined(separator: "、")
        }

        var spokenHeader: String {
            [spokenFeature, note].compactMap(\.self).joined(separator: "，")
        }

        /// 一格一格唸，每格都帶欄名：「AI 整理，免費版，每月約 40 分鐘，10,000 字」。
        func spoken(_ cell: Cell, column: String) -> String {
            "\(spokenFeature)，\(column)，\(cell.spokenText)"
        }
    }

    static let featureColumn = "功能"
    static let freeColumn = "免費版"
    static let plusColumn = "Plus"

    /// Plus 欄名下面的「每月 600 點」。
    let plusNote: String?
    let rows: [Row]
    /// 表格最下面一行。
    let summary: String?

    init(rules: PlusRules?) {
        plusNote = rules.map { "每月 \(PlusNumber.text($0.monthlyPoints)) 點" }
        summary = rules.map(Self.summary)
        rows = [
            Row(features: ["錄音、轉文字"], free: .unlimited, plus: .unlimited),
            Self.tidyRow(rules),
            Self.rewriteRow(rules),
            Self.reviewRow(rules),
        ]
    }

    private static func summary(_ rules: PlusRules) -> String {
        let points = PlusNumber.text(rules.monthlyPoints)
        let hours = PlusNumber.text(rules.plusExample.hours)
        let rewrites = PlusNumber.text(rules.plusExample.rewrites)
        return "\(points) 點，夠整理 \(hours) 小時，再改寫 \(rewrites) 篇。"
    }

    private static func tidyRow(_ rules: PlusRules?) -> Row {
        var free = Cell.unknown
        var plus = Cell.unknown
        if let rules {
            free = Cell(
                text: "每月約 \(PlusNumber.text(rules.freeMonthlyMinutes)) 分鐘",
                note: "\(PlusNumber.text(rules.freeMonthlyChars)) 字"
            )
            plus = Cell(
                text: "每小時 \(PlusNumber.text(rules.pointsPerHour)) 點",
                note: "約 \(PlusNumber.text(rules.charsPerHour)) 字"
            )
        }
        return Row(features: ["AI 整理"], note: "刪贅字、分段", free: free, plus: plus)
    }

    private static func rewriteRow(_ rules: PlusRules?) -> Row {
        var plus = Cell.unknown
        if let rules {
            plus = Cell(
                text: "每篇 \(PlusNumber.text(rules.pointsPerRewrite)) 點",
                note: "以 \(PlusNumber.text(rules.rewriteExampleChars)) 字算"
            )
        }
        return Row(
            features: ["改寫成新稿"],
            note: "知識文章、口播稿等六種",
            free: .notIncluded,
            plus: plus
        )
    }

    private static func reviewRow(_ rules: PlusRules?) -> Row {
        var plus = Cell.unknown
        if let rules {
            plus = Cell(text: "每次 \(PlusNumber.text(rules.minPoints)) 點起")
        }
        return Row(
            features: ["請 AI 看整篇", "拆成幾篇", "潤飾這段"],
            free: .notIncluded,
            plus: plus
        )
    }
}
