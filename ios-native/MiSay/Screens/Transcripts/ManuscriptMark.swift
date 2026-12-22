import Foundation

/// 稿子上的標記要放在哪（2026-12-20 米：「開工」，依 12/20 交接）。全是純函式，位置都是 UTF-16，跟 UITextView 一樣；
/// 怎麼畫在 `ManuscriptTextView`。
enum ManuscriptMark {
    /// 稿子夠長才捲到上次停的地方：短的一眼看得完，捲了反而找不到開頭。
    static let resumeMinimumCharacters = 800

    /// 「上次停在這裡」放哪：有空行放空行，沒有就放那一行的尾巴。
    enum ResumeSlot: Equatable {
        case blankLine(Int)
        case lineEnd(Int)
    }

    /// 剛接進來的那段在新的字裡的範圍，頭尾的空行不算。原本整篇是空的就不標（整篇都是剛補的），回 nil。
    /// `Change.between` 只認「前後一樣的字」：補的那段跟下一段開頭一樣時（兩段都是「我覺得」），
    /// 範圍會往後歪幾個字、沾到下一段。所以往前挪回剛好是整段的位置；挪一格的條件是頭尾那個字一樣，字才不會變。
    static func addedRange(from before: String, to after: String) -> NSRange? {
        guard !Transcript.isBlank(before) else {
            return nil
        }
        let change = EditHistory.Change.between(before, after)
        let text = after as NSString
        let length = (change.inserted as NSString).length
        guard length > 0 else {
            return nil
        }
        let found = trimmed(NSRange(location: change.location, length: length), in: text)
        guard change.removed.isEmpty else {
            return found
        }
        var start = change.location
        while true {
            let candidate = trimmed(NSRange(location: start, length: length), in: text)
            if let candidate, isWholeLines(candidate, in: text) {
                return candidate
            }
            guard start > 0,
                  text.character(at: start - 1) == text.character(at: start + length - 1)
            else {
                return found
            }
            start -= 1
        }
    }

    /// 字改了之後標記跟著挪；標的那段整個被刪掉、換掉就回 nil。
    /// 貼著頭尾打的字不算進來：那是新寫的，不是剛補的。
    static func shifted(_ range: NSRange, by change: EditHistory.Change) -> NSRange? {
        let removedLength = (change.removed as NSString).length
        let insertedLength = (change.inserted as NSString).length
        let editEnd = change.location + removedLength
        let rangeEnd = NSMaxRange(range)
        let delta = insertedLength - removedLength
        if editEnd <= range.location {
            return NSRange(location: range.location + delta, length: range.length)
        }
        if change.location >= rangeEnd {
            return range
        }
        var start = range.location
        var end = rangeEnd + delta
        if change.location <= range.location {
            start = change.location + insertedLength
        } else if editEnd > rangeEnd {
            // 一路改到下一段：換上去的字歸誰說不準，只留確定還是這段的。
            end = change.location
        }
        return end > start ? NSRange(location: start, length: end - start) : nil
    }

    /// 「剛補的」放哪個空行：先看段落上面，沒有才看下面，都沒有就不放。
    static func labelSlot(for range: NSRange, in text: NSString) -> Int? {
        guard range.length > 0, NSMaxRange(range) <= text.length else {
            return nil
        }
        return blankLine(above: range.location, in: text)
            ?? blankLine(below: NSMaxRange(range) - 1, in: text)
    }

    static func resumeSlot(at offset: Int, in text: NSString) -> ResumeSlot {
        let location = min(max(0, offset), text.length)
        let line = text.paragraphRange(for: NSRange(location: location, length: 0))
        if isBlank(line, in: text) {
            return .blankLine(line.location)
        }
        if let blank = blankLine(below: location, in: text) {
            return .blankLine(blank)
        }
        var end = NSMaxRange(line)
        while end > line.location, isNewline(text.character(at: end - 1)) {
            end -= 1
        }
        return .lineEnd(end)
    }

    /// 打開時要捲到第幾格。稿子太短、那附近改過找不到、沒記過都回 nil。
    static func resumeOffset(of point: InsertionPoint?, in text: String) -> Int? {
        guard let point, !point.before.isEmpty || !point.after.isEmpty,
              DictationStats.countCharacters(text) >= resumeMinimumCharacters,
              let offset = point.resolvedOffset(in: text)
        else {
            return nil
        }
        return TextOffsets.utf16Range(of: offset ..< offset, in: text).location
    }

    /// `location` 那一段的上一行是空行就回它的位置。
    private static func blankLine(above location: Int, in text: NSString) -> Int? {
        let line = text.paragraphRange(for: NSRange(location: location, length: 0))
        guard line.location > 0 else {
            return nil
        }
        let previous = text.paragraphRange(for: NSRange(location: line.location - 1, length: 0))
        return isBlank(previous, in: text) ? previous.location : nil
    }

    /// 下一行是空行就回它的位置。最後一個字是換行時，後面還有一行空的。
    private static func blankLine(below location: Int, in text: NSString) -> Int? {
        let line = text.paragraphRange(for: NSRange(location: location, length: 0))
        let next = NSMaxRange(line)
        guard next < text.length else {
            return next > 0 && isNewline(text.character(at: next - 1)) ? next : nil
        }
        let following = text.paragraphRange(for: NSRange(location: next, length: 0))
        return isBlank(following, in: text) ? next : nil
    }

    private static func trimmed(_ range: NSRange, in text: NSString) -> NSRange? {
        var start = range.location
        var end = NSMaxRange(range)
        while start < end, isSpace(text.character(at: start)) {
            start += 1
        }
        while end > start, isSpace(text.character(at: end - 1)) {
            end -= 1
        }
        return end > start ? NSRange(location: start, length: end - start) : nil
    }

    private static func isWholeLines(_ range: NSRange, in text: NSString) -> Bool {
        let end = NSMaxRange(range)
        let startsLine = range.location == 0 || isNewline(text.character(at: range.location - 1))
        let endsLine = end == text.length || isNewline(text.character(at: end))
        return startsLine && endsLine
    }

    private static func isBlank(_ range: NSRange, in text: NSString) -> Bool {
        (range.location ..< NSMaxRange(range)).allSatisfy { isSpace(text.character(at: $0)) }
    }

    private static func isSpace(_ unit: unichar) -> Bool {
        contains(unit, in: .whitespacesAndNewlines)
    }

    private static func isNewline(_ unit: unichar) -> Bool {
        contains(unit, in: .newlines)
    }

    /// 半個 emoji 換不成字，當作不是空白。
    private static func contains(_ unit: unichar, in set: CharacterSet) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else {
            return false
        }
        return set.contains(scalar)
    }
}
