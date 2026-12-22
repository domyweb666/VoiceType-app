import Foundation

/// 改寫後核對數字（2026-12-22 米：「做核對數字」）：原篇寫「大概不到一百則」，改寫稿寫成「不到一百則」就標出來。
/// 提示詞寫了要留，標題還是會漏，所以在手機上再對一次。
/// 不送任何地方、不存檔、不改稿。原篇沒有的數字、補出來的因果都不管。
struct HedgeCheck: Equatable, Sendable {
    struct Finding: Equatable, Identifiable, Sendable {
        /// 在標題裡；不然就是在正文。
        let isInTitle: Bool
        /// 數字在標題或正文的第幾個字到第幾個字。
        let range: Range<Int>
        /// 少了哪幾個字：「大概」「不到」。
        let missing: [String]
        let excerpt: Excerpt
        let original: Excerpt

        var id: String {
            "\(isInTitle)-\(range.lowerBound)"
        }
    }

    /// 那個數字跟前後幾個字。
    struct Excerpt: Equatable, Sendable {
        let before: String
        let word: String
        let after: String
    }

    static let excerptLength = 14
    /// 「一個、一些」幾乎都不是在講數量。
    private static let ignoredValue: Double = 1
    /// 比這小的數字到處都有（三件事、三年），後面的字一樣才當成同一件事。
    private static let commonBelow: Double = 10

    let findings: [Finding]

    init(source: String, title: String?, body: String) {
        let original = MeaningText(source)
        let spoken = HedgedNumber.all(in: original, .strict)
        guard spoken.contains(where: { !$0.hedges.isEmpty }) else {
            findings = []
            return
        }
        let parts = [(text: title ?? "", isTitle: true), (text: body, isTitle: false)]
        findings = parts.flatMap { part in
            let text = MeaningText(part.text)
            return HedgedNumber.all(in: text, .lenient).compactMap { number -> Finding? in
                guard let match = Self.lostHedges(of: number, in: spoken) else {
                    return nil
                }
                return Finding(
                    isInTitle: part.isTitle,
                    range: number.range,
                    missing: match.missing,
                    excerpt: Self.excerpt(at: number.range, in: text.originals),
                    original: Self.excerpt(at: match.source.range, in: original.originals)
                )
            }
        }
    }

    /// 原篇講到這個數字，每次都帶著、這裡卻沒有的約略詞。原篇有一次沒帶，就不算少。
    private static func lostHedges(
        of number: HedgedNumber,
        in spoken: [HedgedNumber]
    ) -> (missing: [String], source: HedgedNumber)? {
        guard number.value != ignoredValue else {
            return nil
        }
        let sameValue = spoken.filter { isSame($0.value, number.value) }
        let sameUnit = sameValue.filter { $0.unit == number.unit }
        let isWhole = number.value == number.value.rounded()
        let isCommon = isWhole && number.value < commonBelow
        let candidates = sameUnit.isEmpty && !isCommon ? sameValue : sameUnit
        guard let source = candidates.first else {
            return nil
        }
        let missing = HedgedNumber.Hedge.allCases.compactMap { hedge -> String? in
            let isAlways = candidates.allSatisfy { $0.hedges[hedge] != nil }
            return isAlways && number.hedges[hedge] == nil ? source.hedges[hedge] : nil
        }
        return missing.isEmpty ? nil : (missing, source)
    }

    private static func isSame(_ first: Double, _ second: Double) -> Bool {
        let tolerance = 1e-9
        return abs(first - second) <= max(abs(first), abs(second)) * tolerance
    }

    private static func excerpt(at range: Range<Int>, in characters: [Character]) -> Excerpt {
        let start = max(0, range.lowerBound - excerptLength)
        let end = min(characters.count, range.upperBound + excerptLength)
        let before = oneLine(characters[start ..< range.lowerBound])
        let after = oneLine(characters[range.upperBound ..< end])
        return Excerpt(
            before: start > 0 ? "…" + before : before,
            word: oneLine(characters[range]),
            after: end < characters.count ? after + "…" : after
        )
    }

    private static func oneLine(_ characters: ArraySlice<Character>) -> String {
        String(characters.map { $0.isNewline ? " " : $0 })
    }

    /// 長稿放到背景算。
    static func compare(source: String, title: String?, body: String) async -> HedgeCheck {
        await Task.detached(priority: .userInitiated) {
            HedgeCheck(source: source, title: title, body: body)
        }.value
    }
}
