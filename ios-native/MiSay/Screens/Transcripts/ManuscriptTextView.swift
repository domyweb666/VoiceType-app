import UIKit

/// 稿子上畫得出標記的編輯框（2026-12-20 米：「開工」，依 12/20 交接）：「剛補的」與「上次停在這裡」。
/// 標記是疊在編輯框裡的小 view，字一個都不動，存檔、複製出去的不會多東西。
/// 不准讀 layoutManager：一讀就掉回 TextKit 1（v0.2.7 白畫面那條路），位置一律問 `caretRect`。
/// 新的排版引擎沒捲到的地方高度是估的，捲過去會變，所以每次重排都重算；沒有標記就馬上走。
final class ManuscriptTextView: UITextView {
    private var added: [AddedMark] = []
    private var resumeMark: ResumeMark?
    /// 標記的位置是照這份字記的。自己留一份，不管字是打的還是整份換掉的，比一次就知道差在哪。
    private var markedText = ""

    override func layoutSubviews() {
        super.layoutSubviews()
        // 注音選字中不動；選好字會再排一次。
        guard !added.isEmpty || resumeMark != nil, markedTextRange == nil else {
            return
        }
        for mark in added {
            mark.place(in: self)
        }
        resumeMark?.place(in: self)
    }

    /// 補錄接好了：一段一個「剛補的」，底色亮一下。只活在這次打開。
    func showAdded(_ ranges: [NSRange]) {
        let length = textStorage.length
        let usable = ranges.filter { $0.length > 0 && NSMaxRange($0) <= length }
        guard !usable.isEmpty else {
            return
        }
        markedText = text
        for range in usable {
            let mark = AddedMark(range: range, text: textStorage.string as NSString)
            added.append(mark)
            mark.appear(in: self)
        }
        setNeedsLayout()
        UIAccessibility.post(notification: .announcement, argument: "剛補的那段放進來了")
    }

    /// 捲到上次停的地方，放上標記。不放游標、不升鍵盤。
    func showResume(at offset: Int) {
        guard offset <= textStorage.length, resumeMark == nil else {
            return
        }
        markedText = text
        UIView.performWithoutAnimation {
            scrollRangeToVisible(NSRange(location: offset, length: 0))
            layoutIfNeeded()
        }
        scrollIntoUpperPart(offset)
        let slot = ManuscriptMark.resumeSlot(at: offset, in: textStorage.string as NSString)
        let mark = ResumeMark(slot: slot)
        resumeMark = mark
        mark.appear(in: self)
        setNeedsLayout()
        UIAccessibility.post(notification: .announcement, argument: "捲到上次停的地方了")
    }

    /// 字換了（打字、復原、整份換掉）都叫這裡：「上次停在這裡」一改字就拿掉，「剛補的」跟著挪。
    func textChanged() {
        guard !added.isEmpty || resumeMark != nil else {
            return
        }
        let current = text ?? ""
        guard current != markedText else {
            return
        }
        let change = EditHistory.Change.between(markedText, current)
        markedText = current
        resumeMark?.remove()
        resumeMark = nil
        let content = current as NSString
        added.removeAll { !$0.follow(change, in: content) }
        setNeedsLayout()
    }

    /// 第幾格的游標框。還沒排好版時系統會回無限大，當作不知道。
    func caretFrame(at offset: Int) -> CGRect? {
        guard let caret = position(from: beginningOfDocument, offset: offset) else {
            return nil
        }
        let frame = caretRect(for: caret)
        guard frame.minX.isFinite, frame.minY.isFinite, frame.height.isFinite else {
            return nil
        }
        return frame
    }

    /// 字排在左右哪裡到哪裡。
    var textColumn: (left: CGFloat, right: CGFloat) {
        let padding = textContainer.lineFragmentPadding
        return (
            textContainerInset.left + padding,
            bounds.width - textContainerInset.right - padding
        )
    }

    /// 系統只捲到剛好看得見（貼著底邊），再往上提一點，後面接著的字也看得到。
    private func scrollIntoUpperPart(_ offset: Int) {
        guard let caret = caretFrame(at: offset) else {
            return
        }
        let top = -adjustedContentInset.top
        let bottom = max(top, contentSize.height + adjustedContentInset.bottom - bounds.height)
        let wanted = caret.midY - bounds.height * Token.Manuscript.resumeViewportShare
        let target = CGPoint(x: contentOffset.x, y: min(max(wanted, top), bottom))
        setContentOffset(target, animated: false)
    }
}

/// 畫面那邊叫得到的：底下的編輯框由 SwiftUI 建，只有把手拿得到。
@MainActor
extension PlainTextHandle {
    /// 注音正選到一半。
    var isComposing: Bool {
        textView?.markedTextRange != nil
    }

    func markAdded(_ ranges: [NSRange]) {
        (textView as? ManuscriptTextView)?.showAdded(ranges)
    }

    func markResume(at offset: Int) {
        (textView as? ManuscriptTextView)?.showResume(at: offset)
    }
}
