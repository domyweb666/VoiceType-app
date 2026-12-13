import Foundation
import Observation

/// 方塊 M7：一般設定（詞彙、潤飾方式、自動複製）。都不是秘密，放 UserDefaults；金鑰在 M6。
/// 外觀與字級跟系統走，不另外存。
@Observable
final class AppSettings {
    static let shared = AppSettings()

    private enum Key {
        static let autoCopy = "autoCopy"
        static let liveTranscriptionWiFiOnly = "liveTranscriptionWiFiOnly"
        static let keepsRecordingsForever = "keepsRecordingsForever"
        static let vocabulary = "vocabulary"
        /// 2026-11-08 起不讀舊的 "polishPrompt"（提示詞全文不再給改），只存選了哪一項。
        static let polishStyle = "polishStyle"
        static let hasSeenCostNotice = "hasSeenCostNotice"
        static let autoVocabulary = "autoVocabulary"
        static let autoAddedVocabulary = "autoAddedVocabulary"
        static let rejectedVocabulary = "rejectedVocabulary"
        static let lastAutoVocabularyAt = "lastAutoVocabularyAt"
        // 2026-11-25 起不讀舊的 "learnFromEdits"、"learnedHabits"、"lastLearningReport"（不再照修改改提示詞）。
        static let usesPlainEditor = "usesPlainEditor"
        static let transcriptionEngine = "transcriptionEngine"
        static let reducesBackgroundNoise = "reducesBackgroundNoise"
        static let usesAirPodsHighQuality = "usesAirPodsHighQuality"
    }

    /// 自動加入的詞最多留幾個。2026-11-25 起詞彙不佔轉錄提示詞的 200 字，從 20 放寬；
    /// 轉錄一次最多送 300 個（`TranscriptionKeywords`），留位子給手動加的。
    static let maxAutoVocabulary = 100

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        autoCopy = defaults.object(forKey: Key.autoCopy) as? Bool ?? false
        liveTranscriptionWiFiOnly = defaults.bool(forKey: Key.liveTranscriptionWiFiOnly)
        keepsRecordingsForever = defaults.bool(forKey: Key.keepsRecordingsForever)
        vocabulary = defaults.stringArray(forKey: Key.vocabulary) ?? []
        // 2026-11-18 預設換成「改得好讀」：已經錄過音（看過費用說明）卻沒選過的人，照舊用保留原聲，
        // 而且寫進去，之後不會因為預設再換而跟著變。
        let storedStyle = defaults.string(forKey: Key.polishStyle) ?? ""
        let hasRecordedBefore = defaults.bool(forKey: Key.hasSeenCostNotice)
        let chosenStyle = PolishStyle(rawValue: storedStyle)
        let fallback: PolishStyle = hasRecordedBefore ? .existingUserStyle : .defaultStyle
        polishStyle = chosenStyle ?? fallback
        if chosenStyle == nil, hasRecordedBefore {
            defaults.set(fallback.rawValue, forKey: Key.polishStyle)
        }
        hasSeenCostNotice = defaults.bool(forKey: Key.hasSeenCostNotice)
        autoVocabulary = defaults.object(forKey: Key.autoVocabulary) as? Bool ?? true
        autoAddedVocabulary = defaults.stringArray(forKey: Key.autoAddedVocabulary) ?? []
        rejectedVocabulary = defaults.stringArray(forKey: Key.rejectedVocabulary) ?? []
        lastAutoVocabularyAt = defaults.object(forKey: Key.lastAutoVocabularyAt) as? Date
        usesPlainEditor = defaults.object(forKey: Key.usesPlainEditor) as? Bool ?? true
        let storedEngine = defaults.string(forKey: Key.transcriptionEngine) ?? ""
        transcriptionEngine = TranscriptionEngine(rawValue: storedEngine) ?? .openAI
        reducesBackgroundNoise = defaults.bool(forKey: Key.reducesBackgroundNoise)
        usesAirPodsHighQuality = defaults.bool(forKey: Key.usesAirPodsHighQuality)
    }

    /// 錄音面板「整理中」那句費用說明只出現第一次（06-首次體驗 錄音面板「第一次」）。
    var hasSeenCostNotice: Bool {
        didSet { defaults.set(hasSeenCostNotice, forKey: Key.hasSeenCostNotice) }
    }

    /// 整理完自動複製（F1）。2026-11-24 起預設關：稿子在米說裡寫完才帶走。自己選過的照舊。
    var autoCopy: Bool {
        didSet { defaults.set(autoCopy, forKey: Key.autoCopy) }
    }

    /// S4-2：錄音中先整理只用 Wi-Fi。預設關（米 11/08 照建議）：走路時沒有 Wi-Fi，開了等於沒有邊錄邊轉。
    var liveTranscriptionWiFiOnly: Bool {
        didSet { defaults.set(liveTranscriptionWiFiOnly, forKey: Key.liveTranscriptionWiFiOnly) }
    }

    /// 文字稿用米說自己的編輯框（`PlainDraftEditor`）。2026-11-24 轉正，預設開；存過選擇的人照舊。
    /// 設定裡的開關是反過來的「用舊的編輯框」。
    var usesPlainEditor: Bool {
        didSet { defaults.set(usesPlainEditor, forKey: Key.usesPlainEditor) }
    }

    /// 轉錄用哪一個（2026-12-09 米：「兩個並存，先比」）。預設 OpenAI，沒選過、存的值認不得都是它。
    /// Apple 本機在「進階」選，語音模型裝好才會存成它。
    var transcriptionEngine: TranscriptionEngine {
        didSet { defaults.set(transcriptionEngine.rawValue, forKey: Key.transcriptionEngine) }
    }

    /// 錄音開 iPhone 內建的人聲處理（2026-12-12 米：「先做人聲處理」）。預設關，米要真機比開跟關。
    /// 錄音開始時讀一次，錄到一半改不影響正在錄的那段。
    var reducesBackgroundNoise: Bool {
        didSet { defaults.set(reducesBackgroundNoise, forKey: Key.reducesBackgroundNoise) }
    }

    /// 錄音用 AirPods 的麥克風，iOS 26 以上要高音質（2026-12-13 米：「AirPods 高音質錄音也做一下」）。
    /// 預設關，關著照舊只用 iPhone 麥克風。錄音開始時讀一次，錄到一半改不影響正在錄的那段。
    var usesAirPodsHighQuality: Bool {
        didSet { defaults.set(usesAirPodsHighQuality, forKey: Key.usesAirPodsHighQuality) }
    }

    /// K4：錄音一直留著（預設關，照舊文字稿存好後留 7 天）。打開時，有文字稿的錄音壓成 m4a 留著。
    var keepsRecordingsForever: Bool {
        didSet { defaults.set(keepsRecordingsForever, forKey: Key.keepsRecordingsForever) }
    }

    /// 自訂詞彙（F2）：進轉錄的 keywords 與潤飾提示詞。
    var vocabulary: [String] {
        didSet { defaults.set(vocabulary, forKey: Key.vocabulary) }
    }

    /// 潤飾二選一（2026-11-08 取代 F3 的可改提示詞）。新裝的預設改得好讀，舊使用者沒選過的是保留原聲。
    var polishStyle: PolishStyle {
        didSet { defaults.set(polishStyle.rawValue, forKey: Key.polishStyle) }
    }

    /// 2026-11-24 起畫面上不給選，存過的值也不讀：存著別的模型的人沒地方換回來。
    let polishModel = Polisher.defaultModel

    // MARK: - 2026-11-08 自動詞彙（米選：詞彙直接加入）

    /// 抓到聽錯又被改對的詞，直接加進自訂詞彙。預設開。
    var autoVocabulary: Bool {
        didSet { defaults.set(autoVocabulary, forKey: Key.autoVocabulary) }
    }

    /// 哪些詞是自動加的，舊的在前。詞彙頁標「自動」、滿了先刪最舊的自動詞，手動加的不動。
    private(set) var autoAddedVocabulary: [String] {
        didSet { defaults.set(autoAddedVocabulary, forKey: Key.autoAddedVocabulary) }
    }

    /// 自動加過、被人刪掉的詞，之後不再自動加回來。
    private(set) var rejectedVocabulary: [String] {
        didSet { defaults.set(rejectedVocabulary, forKey: Key.rejectedVocabulary) }
    }

    /// 上次真的自動加進一個新詞的時間；詞彙頁狀態列寫「3 天前」。從沒加過是 nil（2026-11-09）。
    private(set) var lastAutoVocabularyAt: Date? {
        didSet { defaults.set(lastAutoVocabularyAt, forKey: Key.lastAutoVocabularyAt) }
    }

    func isAutoAdded(_ word: String) -> Bool {
        autoAddedVocabulary.contains(word)
    }

    /// 加進自訂詞彙，回真的留下來的那幾個。已經有的、被刪過的不加；超過上限刪最舊的自動詞。
    @discardableResult
    func addAutoVocabulary(_ words: [String], now: Date = .now) -> [String] {
        let existing = Set(vocabulary.map { $0.lowercased() })
        let rejected = Set(rejectedVocabulary.map { $0.lowercased() })
        var added: [String] = []
        for word in words {
            let key = word.lowercased()
            let isNew = !existing.contains(key) && !rejected.contains(key)
            if isNew, !added.contains(where: { $0.lowercased() == key }) {
                added.append(word)
            }
        }
        vocabulary += added
        autoAddedVocabulary += added
        while autoAddedVocabulary.count > Self.maxAutoVocabulary {
            let oldest = autoAddedVocabulary.removeFirst()
            vocabulary.removeAll { $0 == oldest }
        }
        let kept = added.filter { autoAddedVocabulary.contains($0) }
        if !kept.isEmpty {
            lastAutoVocabularyAt = now
        }
        return kept
    }

    /// 詞彙頁左滑刪除。照詞刪不照位置：詞彙頁有篩選與搜尋，畫面上的第幾列對不上清單的第幾個（2026-11-09）。
    /// 刪的是自動加的詞，就記住不再加回來。
    func removeVocabulary(_ word: String) {
        vocabulary.removeAll { $0 == word }
        if autoAddedVocabulary.contains(word) {
            autoAddedVocabulary.removeAll { $0 == word }
            rejectedVocabulary.append(word)
        }
    }
}
