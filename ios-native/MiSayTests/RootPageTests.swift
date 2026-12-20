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

    private func landing(
        from page: RootPage,
        step: Int,
        translation: CGFloat,
        velocity: CGFloat = 0
    ) -> RootPage {
        page.landing(step: step, translation: translation, velocity: velocity, width: width)
    }
}
