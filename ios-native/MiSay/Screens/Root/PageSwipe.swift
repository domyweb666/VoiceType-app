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

/// 手停住以後系統回報的速度還是停住前的舊值，所以自己記手指最後一次真的在動是什麼時候。
/// 每次拖都從新的一份開始。
struct PageSwipePace {
    /// 停超過這麼久才放手，就當成沒有在甩。
    static let stillSeconds: TimeInterval = 0.1
    /// 手指按著不動也會一直回報很小的移動，離上次記的位置不到這麼遠就不算在動。
    static let smallestMove: CGFloat = 1

    private var position: CGFloat = 0
    private var movedAt: TimeInterval

    init(startedAt time: TimeInterval) {
        movedAt = time
    }

    mutating func move(to translation: CGFloat, at time: TimeInterval) {
        guard abs(translation - position) >= Self.smallestMove else {
            return
        }
        position = translation
        movedAt = time
    }

    /// 放手時該用的速度：剛動完照系統給的，停過就是零。
    func releaseVelocity(_ velocity: CGFloat, at time: TimeInterval) -> CGFloat {
        time - movedAt > Self.stillSeconds ? 0 : velocity
    }
}

@MainActor
final class PageSwipeHandler: NSObject, UIGestureRecognizerDelegate {
    /// 橫的要比直的多這麼多倍才算換頁，斜著捲清單不會誤認。
    static let horizontalRatio: CGFloat = 1.5

    let pan = UIPanGestureRecognizer()
    var swipe: PageSwipe
    private weak var touchedView: UIView?
    private weak var latestTouch: UITouch?
    private weak var dragTouch: UITouch?
    private var pace = PageSwipePace(startedAt: 0)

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
        latestTouch = touch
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

    /// 手指這一下發生的時間。不用「現在」，不然畫面卡一下會把快甩誤認成停住。兩個都是從開機算起的秒數。
    private var touchTime: TimeInterval {
        dragTouch?.timestamp ?? CACurrentMediaTime()
    }

    @objc private func panned() {
        let moved = pan.translation(in: pan.view).x
        switch pan.state {
        case .began:
            // 認出手勢之前手指已經走了一小段，從零算起畫面才不會跳一下。
            pan.setTranslation(.zero, in: pan.view)
            dragTouch = latestTouch
            pace = PageSwipePace(startedAt: touchTime)
            swipe.onBegan(Self.step(for: pan.velocity(in: pan.view).x))
        case .changed:
            pace.move(to: moved, at: touchTime)
            swipe.onMoved(moved)
        case .ended:
            let velocity = pan.velocity(in: pan.view).x
            swipe.onEnded(moved, pace.releaseVelocity(velocity, at: touchTime))
        case .cancelled, .failed:
            swipe.onEnded(.zero, .zero)
        default:
            break
        }
    }
}
