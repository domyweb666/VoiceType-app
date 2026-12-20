@testable import MiSay
import XCTest

/// 左右滑換頁（2026-12-21）：放手停在哪一頁、滑不滑得過頭、哪些地方要讓手勢。手感只有真機驗得出來。
@MainActor
final class RootPageTests: XCTestCase {
    private let width: CGFloat = 400

    func test三頁由左到右是文字稿錄音設定() {
        XCTAssertEqual(RootPage.home.neighbor(-1), .transcripts)
        XCTAssertEqual(RootPage.home.neighbor(1), .settings)
        XCTAssertNil(RootPage.transcripts.neighbor(-1))
        XCTAssertNil(RootPage.settings.neighbor(1))
    }

    func test慢慢拖超過半頁才換() {
        XCTAssertEqual(landing(from: .home, step: -1, translation: 220), .transcripts)
        XCTAssertEqual(landing(from: .home, step: -1, translation: 180), .home)
        XCTAssertEqual(landing(from: .settings, step: -1, translation: 220), .home)
        XCTAssertEqual(landing(from: .transcripts, step: 1, translation: -220), .home)
    }

    func test輕輕甩一下也換得過去() {
        XCTAssertEqual(landing(from: .home, step: 1, translation: -40, velocity: -1200), .settings)
    }

    func test拖過去又甩回來就留在原地() {
        XCTAssertEqual(landing(from: .home, step: -1, translation: 260, velocity: -900), .home)
    }

    func test剛動完就放手速度照用() {
        let velocity = releaseVelocity(heldFor: 0.02)
        XCTAssertEqual(velocity, -1200)
        XCTAssertEqual(
            landing(from: .home, step: 1, translation: -40, velocity: velocity),
            .settings
        )
    }

    func test停住再放手沒過半就回原頁() {
        let velocity = releaseVelocity(heldFor: 1)
        XCTAssertEqual(velocity, 0)
        XCTAssertEqual(landing(from: .home, step: 1, translation: -40, velocity: velocity), .home)
    }

    func test停住再放手已經過半照樣換() {
        let velocity = releaseVelocity(heldFor: 1)
        XCTAssertEqual(
            landing(from: .home, step: 1, translation: -220, velocity: velocity),
            .settings
        )
    }

    func test剛好停到門檻還算在動超過才算停住() {
        let limit = PageSwipePace.stillSeconds
        XCTAssertEqual(releaseVelocity(heldFor: limit), -1200)
        XCTAssertEqual(releaseVelocity(heldFor: limit + 0.001), 0)
    }

    func test手指按著微微抖不算在動() {
        var pace = PageSwipePace(startedAt: 0)
        pace.move(to: -40, at: 0.1)
        pace.move(to: -40.5, at: 0.6)
        pace.move(to: -39.5, at: 1)
        XCTAssertEqual(pace.releaseVelocity(-1200, at: 1.05), 0)
    }

    func test一點一點慢慢移加起來夠遠就算在動() {
        var pace = PageSwipePace(startedAt: 0)
        pace.move(to: -0.5, at: 0.5)
        pace.move(to: -1, at: 1)
        XCTAssertEqual(pace.releaseVelocity(-10, at: 1.05), -10)
    }

    func test新的一次拖從開始那刻重新算() {
        let pace = PageSwipePace(startedAt: 5)
        XCTAssertEqual(pace.releaseVelocity(-1200, at: 5.05), -1200, "還沒移動就放手，照開始的時間算")
        XCTAssertEqual(pace.releaseVelocity(-1200, at: 6), 0)
    }

    func test一次只露出要去的那一頁() {
        XCTAssertEqual(RootPage.clamped(translation: -50, step: -1, width: width), 0)
        XCTAssertEqual(RootPage.clamped(translation: 900, step: -1, width: width), width)
        XCTAssertEqual(RootPage.clamped(translation: 50, step: 1, width: width), 0)
        XCTAssertEqual(RootPage.clamped(translation: -900, step: 1, width: width), -width)
    }

    func test橫著捲的那排和開關不會被換頁搶走() {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        let strip = UIScrollView(frame: frame)
        let sticker = UIView(frame: frame)
        strip.addSubview(sticker)
        strip.contentSize = CGSize(width: 300, height: 100)
        XCTAssertTrue(PageSwipeHandler.ownsHorizontalDrag(sticker))
        strip.contentSize = CGSize(width: 100, height: 900)
        XCTAssertFalse(PageSwipeHandler.ownsHorizontalDrag(sticker), "直的清單照樣能換頁")
        XCTAssertTrue(PageSwipeHandler.ownsHorizontalDrag(UISwitch()))
    }

    /// 往左快拖 40 點，停 `seconds` 秒才放手；系統回報的還是停住前的 -1200。
    private func releaseVelocity(heldFor seconds: TimeInterval) -> CGFloat {
        var pace = PageSwipePace(startedAt: -0.1)
        pace.move(to: -40, at: 0)
        return pace.releaseVelocity(-1200, at: seconds)
    }

    private func landing(
        from page: RootPage,
        step: Int,
        translation: CGFloat,
        velocity: CGFloat = 0
    ) -> RootPage {
        page.landing(step: step, translation: translation, velocity: velocity, width: width)
    }
}
