import Foundation

/// 2026-12-25：提示詞寫了「一段最多一百字」，模型守不住，整理完在手機上補切。
/// 只動超過 100 字的段：太長的句子在「，但是」「，所以」這類地方改成句號，再照句尾分段。
/// 只准把逗號改句號、插入空行，字一個不動；其他段與原本的換行照原樣。切過的再跑一次不會再變。
enum ParagraphRecut {
    /// 去掉空白後超過這個字數的段才切。
    static let maxCharacters = 100
    /// 切開後一段盡量不超過這個字數；一句本身就更長的，自己成一段。
    static let targetCharacters = 80
    /// 逗號改句號的門檻：逗號前（含逗號）至少幾個字、整句要超過幾個字、逗號後至少幾個字。
    static let minCharactersBeforeCut = 25
    static let minSentenceCharacters = 40
    static let minCharactersAfterCut = 10
    /// 逗號後面是這些字開頭，才把逗號改成句號。
    static let cutWords = [
        "但是", "但", "所以", "而如果", "那如果", "那你", "那現在", "那以往", "那剩餘", "那這",
        "那一篇", "並且", "而功能", "反正", "因為",
    ]
    /// 這些字開頭的句子話還沒講完，不從中間切。
    static let unfinishedOpenings = ["因為", "雖然", "如果", "就算"]

    private static let comma: Character = "，"
    private static let fullStop: Character = "。"
    private static let sentenceEnds: Set<Character> = ["。", "？", "！", "…"]
    private static let paragraphBreak = "\n\n"
    private static let codeFence = "```"
    /// 開頭對結尾。直引號開頭結尾同一個字，照先後配對。
    private static let pairs: [Character: Character] = [
        "「": "」", "『": "』", "（": "）", "(": ")", "《": "》", "〈": "〉",
        "【": "】", "[": "]", "“": "”", "\"": "\"",
    ]
    private static let closers = Set(pairs.values)

    static func recut(_ text: String) -> String {
        var result = ""
        var isInCode = false
        for line in lines(of: text) {
            let isFence = isCodeFence(line.body, isInCode: isInCode)
            if isFence {
                isInCode.toggle()
            }
            result += isFence || isInCode ? line.body : recutLine(line.body)
            result += line.lineBreak
        }
        return result
    }

    /// 換行符號跟著留下來，接回去才會跟原本一模一樣（「\r\n」在 Swift 是一個字元）。
    private static func lines(of text: String) -> [(body: String, lineBreak: String)] {
        var lines: [(body: String, lineBreak: String)] = []
        var body = ""
        for character in text {
            if character.isNewline {
                lines.append((body, String(character)))
                body = ""
            } else {
                body.append(character)
            }
        }
        lines.append((body, ""))
        return lines
    }

    /// 程式碼區塊的頭或尾。同一行又開又關的（```字```）不算。
    private static func isCodeFence(_ line: String, isInCode: Bool) -> Bool {
        let body = line.trimmingCharacters(in: .whitespaces)
        guard body.hasPrefix(codeFence) else {
            return false
        }
        let rest = body.drop { $0 == "`" }
        return isInCode ? rest.isEmpty : !rest.contains("`")
    }

    private static func recutLine(_ line: String) -> String {
        guard length(line) > maxCharacters, isPlainParagraph(line) else {
            return line
        }
        var paragraphs: [String] = []
        var current = ""
        for sentence in sentences(in: line) {
            let isFull = length(current) + length(sentence) > targetCharacters
            if !current.isEmpty, isFull, isPlainParagraph(sentence) {
                paragraphs.append(current)
                current = ""
            }
            current += sentence
        }
        guard !paragraphs.isEmpty else {
            return line
        }
        paragraphs.append(current)
        return paragraphs.joined(separator: paragraphBreak)
    }

    /// 標題、清單、引用不切；切開後會被當成這些記號的地方也不切。
    private static func isPlainParagraph(_ line: String) -> Bool {
        guard case .paragraph = MarkdownLine.parse(line) else {
            return false
        }
        return !line.hasPrefix(codeFence)
    }

    private static func length(_ text: some Sequence<Character>) -> Int {
        text.reduce(0) { $1.isWhitespace ? $0 : $0 + 1 }
    }
}

// MARK: - 找句子

extension ParagraphRecut {
    /// 照句尾拆成一句一句，太長的句子再從逗號拆。句尾後面的空白跟著前一句。
    private static func sentences(in line: String) -> [String] {
        let characters = Array(line)
        let isOutside = outsidePairs(characters)
        var sentences: [String] = []
        var start = 0
        var hasEnded = false
        for index in characters.indices {
            if hasEnded, !characters[index].isWhitespace {
                sentences += cut(characters, isOutside: isOutside, range: start ..< index)
                start = index
                hasEnded = false
            }
            if isOutside[index], isSentenceEnd(characters, at: index) {
                hasEnded = true
            }
        }
        return sentences + cut(characters, isOutside: isOutside, range: start ..< characters.count)
    }

    /// 每個字之後是不是在引號、括號外面。只有開頭沒有結尾的，後面都算在裡面，寧可不切。
    private static func outsidePairs(_ characters: [Character]) -> [Bool] {
        var expected: [Character] = []
        return characters.map { character in
            if let position = expected.lastIndex(of: character) {
                expected.removeSubrange(position...)
            } else if let closer = pairs[character] {
                expected.append(closer)
            }
            return expected.isEmpty
        }
    }

    /// 連著的句尾符號與結尾引號算同一個句尾，停在最後一個。
    /// 引號裡是「？」「！」「…」的，後面常常還接著講（「好嗎？」他說），要後面沒字或另起引號才算。
    private static func isSentenceEnd(_ characters: [Character], at index: Int) -> Bool {
        let next = index + 1 < characters.count ? characters[index + 1] : nil
        if let next, sentenceEnds.contains(next) || closers.contains(next) {
            return false
        }
        guard closers.contains(characters[index]) else {
            return sentenceEnds.contains(characters[index])
        }
        guard let last = characters[..<index].last(where: { !closers.contains($0) }) else {
            return false
        }
        guard last != fullStop else {
            return true
        }
        return sentenceEnds.contains(last) && next.map { pairs[$0] != nil } ?? true
    }

    private static func cut(
        _ characters: [Character],
        isOutside: [Bool],
        range: Range<Int>
    ) -> [String] {
        var pieces: [String] = []
        var start = range.lowerBound
        for index in range where characters[index] == comma && isOutside[index] {
            let rest = characters[(index + 1) ..< range.upperBound]
            guard canCut(before: characters[start ... index], after: rest) else {
                continue
            }
            pieces.append(String(characters[start ..< index]) + String(fullStop))
            start = index + 1
        }
        pieces.append(String(characters[start ..< range.upperBound]))
        return pieces
    }

    private static func canCut(
        before: ArraySlice<Character>,
        after: ArraySlice<Character>
    ) -> Bool {
        let beforeCount = length(before)
        let afterCount = length(after)
        let isLong = beforeCount + afterCount > minSentenceCharacters
        let hasRoom = beforeCount >= minCharactersBeforeCut && afterCount >= minCharactersAfterCut
        guard isLong, hasRoom else {
            return false
        }
        let opening = String(before).trimmingCharacters(in: .whitespaces)
        let rest = String(after)
        let isUnfinished = unfinishedOpenings.contains { opening.hasPrefix($0) }
        return !isUnfinished && cutWords.contains { rest.hasPrefix($0) }
    }
}
