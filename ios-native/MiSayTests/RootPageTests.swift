@testable import MiSay
import XCTest

/// 底部分頁列（2026-12-22）：切回錄音頁時哪些要重跑。畫面與手感只有真機驗得出來。
final class RootPageTests: XCTestCase {
    func test從文字稿切回錄音頁不重送剛取消的整理() {
        XCTAssertFalse(RootPage.transcripts.restartsPendingRunOnReturn)
    }

    func test從設定切回錄音頁要接著整理() {
        XCTAssertTrue(RootPage.settings.restartsPendingRunOnReturn, "剛貼好金鑰，待轉錄要接著跑")
    }
}
