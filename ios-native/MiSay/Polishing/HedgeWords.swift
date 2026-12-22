import Foundation

/// 稿子裡的一個數字，連同它帶著哪幾種約略詞（2026-12-22 改寫後核對數字用）。
struct HedgedNumber {
    enum Hedge: CaseIterable {
        /// 大概、左右。
        case about
        /// 不到。
        case under
    }

    /// 在原文的第幾個字到第幾個字。
    let range: Range<Int>
    let value: Double
    /// 緊接在後面的那個字（則、年、天），小的數字靠它分是不是在數同一種東西。
    let unit: Character?
    /// 帶著的約略詞，跟原文寫的那個字。
    let hedges: [Hedge: String]
}

extension HedgedNumber {
    /// 原篇要真的講了這些才算；改寫稿放寬，換個說法也算有留。
    enum Strictness {
        case strict
        case lenient
    }

    /// 約略詞離數字最多幾個字：「大概剩以前的四分之一」中間隔五個字。
    private static let reachBefore = 8
    private static let reachAfter = 5
    private static let fractionMark = MeaningText.fold("分之")
    private static let aboutBefore = ["大概", "大約", "約莫", "差不多", "將近", "接近"]
    private static let looseAboutBefore = ["約", "近", "快", "幾乎", "估計"]
    private static let aboutAfter = ["左右"]
    private static let looseAboutAfter = ["上下"]
    private static let underBefore = ["不到"]
    private static let looseUnderBefore = ["未滿", "不滿", "少於", "低於"]
    /// 找不到、做不到後面的數字不是「不到多少」。
    private static let verbsBeforeUnder = Set(MeaningText.fold("找看想聽拿做買得達等碰遇學用收辦"))

    static func all(in text: MeaningText, _ strictness: Strictness) -> [HedgedNumber] {
        let numbers = merged(SpokenNumber.all(in: text.folded), in: text.folded)
        return numbers.indices.map { index in
            let range = numbers[index].range
            let floor = index > 0 ? numbers[index - 1].range.upperBound : 0
            let ceiling = index + 1 < numbers.count
                ? numbers[index + 1].range.lowerBound
                : text.folded.count
            let next = text.folded[range.upperBound...].first { $0 != " " }
            return HedgedNumber(
                range: range,
                value: numbers[index].value,
                unit: next,
                hedges: hedges(
                    before: clause(before: range.lowerBound, floor: floor, in: text.folded),
                    after: clause(after: range.upperBound, ceiling: ceiling, in: text.folded),
                    strictness
                )
            )
        }
    }

    /// 四分之一讀成一個值。編號、兩三天這種讀不準的不看。
    private static func merged(
        _ numbers: [SpokenNumber],
        in folded: [Character]
    ) -> [(range: Range<Int>, value: Double)] {
        var result: [(range: Range<Int>, value: Double)] = []
        var index = 0
        while index < numbers.count {
            let number = numbers[index]
            index += 1
            guard number.isExact, !number.isListMarker, let value = number.values.first else {
                continue
            }
            let next = index < numbers.count ? numbers[index] : nil
            let top = next.flatMap {
                isFraction(from: number.range, to: $0.range, in: folded) ? $0.values.first : nil
            }
            if let next, let top, value > 0 {
                result.append((number.range.lowerBound ..< next.range.upperBound, top / value))
                index += 1
            } else {
                result.append((number.range, value))
            }
        }
        return result
    }

    private static func isFraction(
        from bottom: Range<Int>,
        to top: Range<Int>,
        in folded: [Character]
    ) -> Bool {
        folded[bottom.upperBound ..< top.lowerBound].elementsEqual(fractionMark)
    }

    /// 同一句裡、上一個數字之後的那幾個字。
    private static func clause(
        before end: Int,
        floor: Int,
        in folded: [Character]
    ) -> [Character] {
        let start = max(floor, end - reachBefore)
        return Array(folded[start ..< end].reversed().prefix { !isBreak($0) }.reversed())
            .filter { $0 != " " }
    }

    private static func clause(
        after start: Int,
        ceiling: Int,
        in folded: [Character]
    ) -> [Character] {
        let end = min(ceiling, start + reachAfter)
        return folded[start ..< end].prefix { !isBreak($0) }.filter { $0 != " " }
    }

    private static func isBreak(_ character: Character) -> Bool {
        !character.isLetter && !character.isNumber && character != " "
    }

    private static func hedges(
        before: [Character],
        after: [Character],
        _ strictness: Strictness
    ) -> [Hedge: String] {
        let isLenient = strictness == .lenient
        var found: [Hedge: String] = [:]
        found[.about] = first(of: aboutBefore + (isLenient ? looseAboutBefore : []), in: before)
            ?? first(of: aboutAfter + (isLenient ? looseAboutAfter : []), in: after)
        let under = underBefore + (isLenient ? looseUnderBefore : [])
        found[.under] = under.first { word in
            let folded = MeaningText.fold(word)
            guard before.suffix(folded.count).elementsEqual(folded) else {
                return false
            }
            let previous = before.dropLast(folded.count).last
            return previous.map { !verbsBeforeUnder.contains($0) } ?? true
        }
        return found
    }

    private static func first(of words: [String], in characters: [Character]) -> String? {
        let text = String(characters)
        return words.first { text.contains(String(MeaningText.fold($0))) }
    }
}
