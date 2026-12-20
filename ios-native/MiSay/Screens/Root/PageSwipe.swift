import SwiftUI
import UIKit

/// 左右滑換頁的手勢。用系統的拖曳手勢掛在整個 App 最外層的 view：一認到是橫的，底下的清單不會跟著捲，
/// 手指壓著的按鈕也會取消（不然從錄音鈕上滑過去會變成開始錄音）。升起來的頁不在這個 view 裡，不受影響。
struct PageSwipe: UIViewRepresentable {
    /// 這個方向現在能不能換（-1 左邊那頁、1 右邊那頁）。
    let canTurn: (Int) -> Bool
    let onBegan: (Int) -> Void
    let onMoved: (CGFloat) -> Void
    /// 移了多少、放手時的速度。
    let onEnded: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> PageSwipeHandler {
        PageSwipeHandler(swipe: self)
    }

    func makeUIView(context: Context) -> PageSwipeAnchor {
        let anchor = PageSwipeAnchor()
        anchor.isUserInteractionEnabled = false
        anchor.pan = context.coordinator.pan
        return anchor
    }

    func updateUIView(_: PageSwipeAnchor, context: Context) {
        context.coordinator.swipe = self
    }
}

/// 只用來找到最外層的 view，自己不畫東西、不收觸控。
final class PageSwipeAnchor: UIView {
    var pan: UIPanGestureRecognizer?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let pan else {
            return
        }
        pan.view?.removeGestureRecognizer(pan)
        window?.rootViewController?.view.addGestureRecognizer(pan)
    }
}

@MainActor
final class PageSwipeHandler: NSObject, UIGestureRecognizerDelegate {
    /// 橫的要比直的多這麼多倍才算換頁，斜著捲清單不會誤認。
    static let horizontalRatio: CGFloat = 1.5

    let pan = UIPanGestureRecognizer()
    var swipe: PageSwipe
    private weak var touchedView: UIView?

    init(swipe: PageSwipe) {
        self.swipe = swipe
        super.init()
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        pan.addTarget(self, action: #selector(panned))
    }

    func gestureRecognizer(
        _: UIGestureRecognizer,
        shouldReceive touch: UITouch
    ) -> Bool {
        touchedView = touch.view
        return true
    }

    func gestureRecognizerShouldBegin(_: UIGestureRecognizer) -> Bool {
        let velocity = pan.velocity(in: pan.view)
        guard abs(velocity.x) > abs(velocity.y) * Self.horizontalRatio else {
            return false
        }
        return !Self.ownsHorizontalDrag(touchedView) && swipe.canTurn(Self.step(for: velocity.x))
    }

    static func step(for velocity: CGFloat) -> Int {
        velocity > 0 ? -1 : 1
    }

    /// 成就卡那排貼紙自己要橫著捲，開關自己要橫著撥，從它們上面開始滑就讓給它們。
    static func ownsHorizontalDrag(_ view: UIView?) -> Bool {
        var current = view
        while let candidate = current {
            if candidate is UISwitch {
                return true
            }
            let scroller = candidate as? UIScrollView
            if let scroller, scroller.contentSize.width > scroller.bounds.width + 1 {
                return true
            }
            current = candidate.superview
        }
        return false
    }

    @objc private func panned() {
        let moved = pan.translation(in: pan.view).x
        switch pan.state {
        case .began:
            // 認出手勢之前手指已經走了一小段，從零算起畫面才不會跳一下。
            pan.setTranslation(.zero, in: pan.view)
            swipe.onBegan(Self.step(for: pan.velocity(in: pan.view).x))
        case .changed:
            swipe.onMoved(moved)
        case .ended:
            swipe.onEnded(moved, pan.velocity(in: pan.view).x)
        case .cancelled, .failed:
            swipe.onEnded(.zero, .zero)
        default:
            break
        }
    }
}
