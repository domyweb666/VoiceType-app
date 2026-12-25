import Foundation

/// 前段文字稿、後段口語稿的篇，還沒整理的那幾塊現在在哪（2026-12-25）。
/// 短的塊（「謝謝。」）整篇可能有好幾處一樣的字：拿沒有人改過的那份（`originalDraft`）認是哪一處。
/// 認不出來就當找不到：寧可少整理一塊，不換到人改過的、不相干的字。
extension Transcript {
    /// 文字稿裡還沒整理的那幾塊。改過一個字就是人的字，不送也不換。
    var untidiedRest: [String] {
        guard let draftText, let rest = tidyRound?.rest else {
            return []
        }
        return rest.enumerated().compactMap { index, piece in
            let others = Array(rest.dropFirst(index + 1))
            let isHeld = untidiedRange(of: piece, before: others, in: draftText) != nil
            return isHeld && !Self.isBlank(piece) ? piece : nil
        }
    }

    /// 這塊（可能是併起來的、切短的）還好好地在文字稿裡。`rest` 是它後面還沒整理的那幾塊。
    func holdsUntidied(_ piece: String, before rest: [String]) -> Bool {
        guard let draftText else {
            return false
        }
        return untidiedRange(of: piece, before: rest, in: draftText) != nil
    }

    /// 這塊在 `text`（三份稿的其中一份）的哪裡。
    func untidiedRange(
        of piece: String,
        before rest: [String],
        in text: String
    ) -> Range<String.Index>? {
        let original = originalDraft ?? draftText ?? ""
        // 沒改過的那份只有一處，現在也只有一處：就是它，前後都改過也沒關係。
        let isUnique = Self.onlyRange(of: piece, in: original) != nil
        if isUnique, let only = Self.onlyRange(of: piece, in: text) {
            return only
        }
        return originalRange(of: piece, before: rest, in: original).flatMap {
            Self.unmoved($0, of: original, in: text)
        }
    }

    /// 後段一路接到稿子最後面：從最後一塊往前認，每一塊都要緊貼著後面那塊。
    /// 後面又接了別的字的（`followedAt`），要有一塊是整份只有一處的才認得出來。
    private func originalRange(
        of piece: String,
        before rest: [String],
        in original: String
    ) -> Range<String.Index>? {
        var end: String.Index?
        if tidyRound?.followedAt == nil {
            // 接上來時頭尾的空白修掉過，結尾的空白不算。
            let last = rest.last ?? piece
            let hasTail = !original.hasSuffix(last)
            end = hasTail ? Self.endWithoutSpaces(of: original) : original.endIndex
        }
        var found: Range<String.Index>?
        for chunk in ([piece] + rest).reversed() {
            found = Self.onlyRange(of: chunk, in: original)
                ?? end.flatMap { Self.range(of: chunk, in: original, endingAt: $0) }
            end = found?.lowerBound
        }
        return found
    }

    private static func endWithoutSpaces(of text: String) -> String.Index {
        text.lastIndex { !$0.isWhitespace }.map { text.index(after: $0) } ?? text.startIndex
    }

    private static func range(
        of piece: String,
        in text: String,
        endingAt end: String.Index
    ) -> Range<String.Index>? {
        guard !piece.isEmpty, text[..<end].hasSuffix(piece) else {
            return nil
        }
        return text.index(end, offsetBy: -piece.count) ..< end
    }

    /// 人只改過這塊的前面、或只改過後面，才確定還是原來那一處：連同旁邊一小段都要跟沒改過的一樣。
    private static func unmoved(
        _ range: Range<String.Index>,
        of original: String,
        in text: String
    ) -> Range<String.Index>? {
        let nearby = InsertionPoint.contextLength
        let after = original[range.upperBound...].prefix(nearby).endIndex
        let before = original[..<range.lowerBound].suffix(nearby).startIndex
        let start: String.Index
        if text.hasPrefix(original[..<after]) {
            let offset = original.distance(from: original.startIndex, to: range.lowerBound)
            start = text.index(text.startIndex, offsetBy: offset)
        } else if text.hasSuffix(original[before...]) {
            let offset = original.distance(from: range.lowerBound, to: original.endIndex)
            start = text.index(text.endIndex, offsetBy: -offset)
        } else {
            return nil
        }
        return start ..< text.index(start, offsetBy: original[range].count)
    }

    /// 逐字找，只有一處才回；找不到、不只一處都是 nil。
    private static func onlyRange(of piece: String, in text: String) -> Range<String.Index>? {
        guard !piece.isEmpty, let found = text.range(of: piece, options: .literal) else {
            return nil
        }
        let next = text.index(after: found.lowerBound)
        let again = text.range(of: piece, options: .literal, range: next ..< text.endIndex)
        return again == nil ? found : nil
    }
}
