@testable import MiSay
import XCTest

/// 其他頁面那條弧線：捲走就停在頂上、進度一半停在正中間。
final class HorizonPageTests: XCTestCase {
    func testCrestFollowsSkyThenStopsAtTop() {
        let crest = HorizonCrest()
        crest.skyMoved(to: 180)
        XCTAssertEqual(crest.top, 180)
        XCTAssertFalse(crest.isPinned)

        crest.skyMoved(to: -400)
        XCTAssertEqual(crest.top, Token.Horizon.pinnedTop)
        XCTAssertTrue(crest.isPinned)
    }

    func testCrestStaysPinnedWhenSkyRowIsRemoved() {
        let crest = HorizonCrest()
        crest.skyMoved(to: 90)
        crest.skyLeft()
        XCTAssertEqual(crest.top, Token.Horizon.pinnedTop)
        XCTAssertTrue(crest.isPinned)

        crest.skyMoved(to: 90)
        XCTAssertFalse(crest.isPinned)
    }

    func testCrestReturnsWhenComingBackToThePage() {
        let crest = HorizonCrest()
        crest.skyReturned()
        XCTAssertEqual(crest.top, Token.Horizon.pinnedTop)

        crest.skyMoved(to: 180)
        crest.skyLeft()
        crest.skyReturned()
        XCTAssertEqual(crest.top, 180)
        XCTAssertFalse(crest.isPinned)
    }

    func testCrestIsMeasuredFromTheBottomOfTheBar() {
        let crest = HorizonCrest()
        crest.skyMoved(to: 196)
        crest.barMoved(to: 174)
        XCTAssertEqual(crest.top, 22)
        XCTAssertFalse(crest.isPinned)

        crest.skyMoved(to: 178)
        XCTAssertTrue(crest.isPinned)
    }

    func testProgressCountsOnlyTheVisiblePart() {
        let width = Token.Horizon.designWidth
        XCTAssertEqual(HorizonCurve.arcShare(of: 0.5, width: width), 0.5, accuracy: 0.0001)
        XCTAssertGreaterThan(HorizonCurve.arcShare(of: 0, width: width), 0)
        XCTAssertLessThan(HorizonCurve.arcShare(of: 1, width: width), 1)
        XCTAssertEqual(
            HorizonCurve.arcShare(of: 3, width: width),
            HorizonCurve.arcShare(of: 1, width: width)
        )
        XCTAssertEqual(HorizonCurve.arcShare(of: 0.5, width: 0), 0)
    }

    func testSagMatchesDesign() {
        // 設計稿 402 寬、半徑 900，兩端低 22.7。
        XCTAssertEqual(
            HorizonCurve.sag(width: Token.Horizon.designWidth),
            22.7,
            accuracy: 0.1
        )
    }
}
