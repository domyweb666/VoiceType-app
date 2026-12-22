import SwiftUI
import UIKit

/// 「剛補的」：段落旁邊空行上的小標，加上亮一下就退的淡金底。
/// 減少動態打開時只留小標，底色不出現。
@MainActor
final class AddedMark {
    private var range: NSRange
    /// 小標放在第幾格那個空行；沒有空行是 nil，小標就先藏著。
    private var slot: Int?
    private let label = ManuscriptLabel.make("剛補的")
    /// 外框照那段字的位置擺，裡面那塊從上往下長：動畫只動裡面的，捲動時外框照樣跟得上。
    private let highlight = UIView()
    private let fill = UIView()

    init(range: NSRange, text: NSString) {
        self.range = range
        slot = ManuscriptMark.labelSlot(for: range, in: text)
        highlight.isUserInteractionEnabled = false
        fill.isUserInteractionEnabled = false
        fill.backgroundColor = UIColor(Token.Achievements.gold)
            .withAlphaComponent(Token.Manuscript.highlightOpacity)
        fill.layer.cornerRadius = Token.Manuscript.highlightRadius
        highlight.addSubview(fill)
    }

    func appear(in textView: ManuscriptTextView) {
        textView.addSubview(label)
        guard !UIAccessibility.isReduceMotionEnabled else {
            place(in: textView)
            return
        }
        // 放最底下，字才壓在金色上面。
        textView.insertSubview(highlight, at: 0)
        place(in: textView)
        expand()
    }

    func place(in textView: ManuscriptTextView) {
        placeLabel(in: textView)
        guard highlight.superview != nil,
              let top = textView.caretFrame(at: range.location),
              let bottom = textView.caretFrame(at: NSMaxRange(range))
        else {
            return
        }
        var minY = top.minY
        var maxY = bottom.maxY
        if !label.isHidden {
            minY = min(minY, label.frame.minY)
            maxY = max(maxY, label.frame.maxY)
        }
        let outset = Token.Manuscript.highlightOutset
        let frame = CGRect(
            x: 0,
            y: minY - outset,
            width: textView.bounds.width,
            height: max(0, maxY - minY) + outset * 2
        )
        guard highlight.frame != frame else {
            return
        }
        let isResized = highlight.bounds.size != frame.size
        highlight.frame = frame
        if isResized {
            fill.frame = highlight.bounds
        }
    }

    /// 字改了跟著挪。那段整個不見了就把自己收掉，回 false。
    func follow(_ change: EditHistory.Change, in text: NSString) -> Bool {
        guard let moved = ManuscriptMark.shifted(range, by: change) else {
            label.removeFromSuperview()
            highlight.removeFromSuperview()
            return false
        }
        range = moved
        // 在小標那個空行上打字：注音選好之前不重排，先藏起來才不會蓋住正在選的字；重排時再放到新的空行。
        if change.location == slot {
            label.isHidden = true
        }
        slot = ManuscriptMark.labelSlot(for: moved, in: text)
        return true
    }

    private func placeLabel(in textView: ManuscriptTextView) {
        guard let slot, let line = textView.caretFrame(at: slot) else {
            label.isHidden = true
            return
        }
        label.isHidden = false
        let size = ManuscriptLabel.size(of: label)
        let frame = CGRect(
            x: textView.textColumn.left,
            y: line.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        if label.frame != frame {
            label.frame = frame
        }
    }

    private func expand() {
        let full = highlight.bounds
        fill.frame = CGRect(x: 0, y: 0, width: full.width, height: 0)
        UIView.animate(
            withDuration: Token.Manuscript.expandSeconds,
            delay: 0,
            options: [.curveEaseOut, .allowUserInteraction],
            animations: { self.fill.frame = full },
            completion: { _ in self.fadeOut() }
        )
    }

    private func fadeOut() {
        UIView.animate(
            withDuration: Token.Manuscript.fadeSeconds,
            delay: Token.Manuscript.holdSeconds,
            options: [.curveEaseIn, .allowUserInteraction],
            animations: { self.highlight.alpha = 0 },
            completion: { _ in self.highlight.removeFromSuperview() }
        )
    }
}

/// 「上次停在這裡」：像遊戲的存檔點。空行上是兩邊金線夾著小標；沒有空行就把小標放在那一行的尾巴，
/// 尾巴放不下只在底下畫一條線。
@MainActor
final class ResumeMark {
    private let slot: ManuscriptMark.ResumeSlot
    private let label = ManuscriptLabel.make("上次停在這裡")
    private let leftLine = UIView()
    private let rightLine = UIView()

    init(slot: ManuscriptMark.ResumeSlot) {
        self.slot = slot
        for line in [leftLine, rightLine] {
            line.isUserInteractionEnabled = false
            line.backgroundColor = UIColor(Token.Achievements.gold)
        }
    }

    func appear(in textView: ManuscriptTextView) {
        for view in [leftLine, rightLine, label] {
            textView.addSubview(view)
        }
        place(in: textView)
    }

    func remove() {
        for view in [leftLine, rightLine, label] {
            view.removeFromSuperview()
        }
    }

    func place(in textView: ManuscriptTextView) {
        switch slot {
        case let .blankLine(offset):
            placeOnBlankLine(textView.caretFrame(at: offset), in: textView.textColumn)
        case let .lineEnd(offset):
            placeAtLineEnd(textView.caretFrame(at: offset), in: textView.textColumn)
        }
    }

    private func placeOnBlankLine(_ line: CGRect?, in column: (left: CGFloat, right: CGFloat)) {
        guard let line else {
            return show(label: nil, left: nil, right: nil)
        }
        let size = ManuscriptLabel.size(of: label)
        let labelX = (column.left + column.right - size.width) / 2
        let gap = Token.Space.s
        show(
            label: CGRect(
                x: labelX,
                y: line.midY - size.height / 2,
                width: size.width,
                height: size.height
            ),
            left: stroke(from: column.left, to: labelX - gap, at: line.midY),
            right: stroke(from: labelX + size.width + gap, to: column.right, at: line.midY)
        )
    }

    private func placeAtLineEnd(_ line: CGRect?, in column: (left: CGFloat, right: CGFloat)) {
        guard let line else {
            return show(label: nil, left: nil, right: nil)
        }
        let size = ManuscriptLabel.size(of: label)
        let labelX = line.maxX + Token.Space.s
        guard labelX + size.width <= column.right else {
            let underline = stroke(
                from: column.left,
                to: column.right,
                at: line.maxY + Token.Manuscript.resumeLine
            )
            return show(label: nil, left: underline, right: nil)
        }
        let frame = CGRect(
            x: labelX,
            y: line.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        show(label: frame, left: nil, right: nil)
    }

    /// 一條橫線；兩端擠到沒有長度就不畫。
    private func stroke(from left: CGFloat, to right: CGFloat, at middle: CGFloat) -> CGRect? {
        guard right > left else {
            return nil
        }
        let thickness = Token.Manuscript.resumeLine
        return CGRect(
            x: left,
            y: middle - thickness / 2,
            width: right - left,
            height: thickness
        )
    }

    private func show(label labelFrame: CGRect?, left: CGRect?, right: CGRect?) {
        Self.set(label, to: labelFrame)
        Self.set(leftLine, to: left)
        Self.set(rightLine, to: right)
    }

    private static func set(_ view: UIView, to frame: CGRect?) {
        view.isHidden = frame == nil
        if let frame, view.frame != frame {
            view.frame = frame
        }
    }
}

/// 稿子上的小標：淡金底、深字，跟著系統字級放大。點字要穿得過去，所以不收觸控。
@MainActor
enum ManuscriptLabel {
    static func make(_ title: String) -> UILabel {
        let label = UILabel()
        label.text = title
        label.font = .preferredFont(forTextStyle: .caption2)
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = .center
        label.textColor = UIColor(Token.Achievements.onGold)
        label.backgroundColor = UIColor(Token.Achievements.gold)
            .withAlphaComponent(Token.Manuscript.labelOpacity)
        label.layer.cornerRadius = Token.Manuscript.labelRadius
        label.layer.masksToBounds = true
        label.isUserInteractionEnabled = false
        label.isAccessibilityElement = false
        return label
    }

    static func size(of label: UILabel) -> CGSize {
        let text = label.intrinsicContentSize
        return CGSize(
            width: text.width + Token.Manuscript.labelPaddingX * 2,
            height: text.height + Token.Manuscript.labelPaddingY * 2
        )
    }
}
