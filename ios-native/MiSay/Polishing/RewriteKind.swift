import Foundation

/// W1「改寫成…」（2026-11-09 米：定位改給知識型內容創作者，一份錄音要能變成好幾種要用的稿）。
/// 從文字稿出發改寫，存成另外一篇，文字稿不動。提示詞全文寫死在 `RewriteKind+Prompts`，不給改（11/08 決定照舊）。
/// 每份存的是 `rawValue`，畫面用 `title`。
enum RewriteKind: String, CaseIterable, Identifiable {
    case article
    case seo
    case videoScript
    case threads
    case newsletter
    case outline

    /// 超過這麼多字不送：一次改寫整篇，太長會被截斷或等到逾時，半篇不能存。約 25 分鐘的口述。
    /// 2026-12-16 米：「3 萬字的長稿改寫跑不動，就往下調整」，後來「把等待上限拉長、放寬到 6000 字」。
    /// 改寫回來跟原文差不多長，中文一字算 1.5 token：6000 字約 9000 token，Sonnet 5.5 保守算每秒
    /// 50 token 要 3 分鐘，離 `requestTimeoutSeconds` 還有餘；加上思考也在 `Polisher.maxTokens` 之內。
    /// 看整篇、拆成幾篇回的是短 JSON，上限各自另算（`ReviewKind`、`TopicSplit`）。
    static let maxSourceCharacters = 6000
    /// 改寫整篇等多久：回來的跟原文一樣長，比其他請求的 `OpenAIClient.requestTimeoutSeconds` 久。
    static let requestTimeoutSeconds: TimeInterval = 300
    /// W2 補充要求最多幾個字：一兩句話的事，太長就是在重寫提示詞了。
    static let maxInstructionCharacters = 200

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .article: "知識文章"
        case .seo: "SEO 文章"
        case .videoScript: "YouTube 口播稿"
        case .threads: "Threads 串文"
        case .newsletter: "電子報"
        case .outline: "重點與金句"
        }
    }

    /// 選單裡標題下面那一行。
    var summary: String {
        switch self {
        case .article: "照你的推演重排段落，給認識你的讀者讀"
        case .seo: "第一段先回答問題，給從搜尋來的人"
        case .videoScript: "句子短、念得順，對著鏡頭講"
        case .threads: "挑一個觀點，拆成幾篇短的"
        case .newsletter: "像寫信給讀者，一封講一件事"
        case .outline: "大綱、你講過的原話和例子，之後備料用"
        }
    }

    /// 每份存的字串翻回畫面上的名字；認不得的值（以後拿掉的種類）照字串顯示。
    static func title(forStored rawValue: String) -> String {
        RewriteKind(rawValue: rawValue)?.title ?? rawValue
    }

    /// 串文要一篇一篇貼，才有「逐篇複製」。
    static func isThreads(stored rawValue: String?) -> Bool {
        rawValue == threads.rawValue
    }

    /// W2（2026-11-09 米點頭：11/08「提示詞不給改」的例外，只用在改寫、只管這一次）：
    /// 去掉前後空白，空的回 nil；超過字數也回 nil，畫面先擋著不讓送。
    static func cleanedInstruction(_ input: String) -> String? {
        let instruction = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty, instruction.count <= maxInstructionCharacters else {
            return nil
        }
        return instruction
    }

    /// 補充要求接在最後，照它的意思調；「不准補內容」那條寫明它也蓋不掉。
    static func appending(_ instruction: String?, to system: String) -> String {
        guard let instruction else {
            return system
        }
        return system + "\n\n這次的補充要求（照著做；跟上面衝突時照這裡，"
            + "只有「不准補文字稿沒講的事實」那條不能被蓋掉）：\n" + instruction
    }

    /// 文字稿只放在 user 那一則，包著標籤（安全標準五：內容不進 system）。
    static func userContent(text: String) -> String {
        "<transcript>\n\(text)\n</transcript>"
    }
}
