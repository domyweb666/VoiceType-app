@testable import MiSay
import UIKit
import XCTest

/// 底部原生分頁列（2026-12-22）。直接看測試時開著的那個 App：三個分頁在不在、打開一篇時收不收、退回來有沒有回來。
/// 只准在模擬器跑：會寫進文字稿資料夾，測完刪掉自己那一篇。
@MainActor
final class TabBarTests: XCTestCase {
    private let store = TranscriptStore()

    func test打開是三個分頁_停在錄音() throws {
        let tabs = try XCTUnwrap(tabController(), "找不到系統的分頁列")
        XCTAssertEqual(tabs.tabBar.items?.map(\.title), ["文字稿", "錄音", "設定"])
        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertTrue(isBarShown(tabs))
    }

    func test打開一篇分頁列收起來_退回清單又出現() async throws {
        let tabs = try XCTUnwrap(tabController(), "找不到系統的分頁列")
        let transcript = Transcript(durationSeconds: 1, rawText: "分頁列測試")
        try store.save(transcript)
        defer { try? store.delete(id: transcript.id) }

        NotificationRouter.shared.openTranscriptID = transcript.id
        try await waitUntil { tabs.selectedIndex == 0 && !isBarShown(tabs) }
        XCTAssertEqual(tabs.selectedIndex, 0, "點通知要換到文字稿")
        XCTAssertFalse(isBarShown(tabs), "打開稿子時分頁列要讓開")

        try popToRoot(in: tabs)
        try await waitUntil { isBarShown(tabs) }
        XCTAssertTrue(isBarShown(tabs), "回到清單，分頁列要回來")
    }
}

private extension TabBarTests {
    func tabController() -> UITabBarController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let roots = scenes.flatMap(\.windows).compactMap(\.rootViewController)
        return roots.lazy.compactMap { self.first(UITabBarController.self, in: $0) }.first
    }

    func first<Found: UIViewController>(
        _ type: Found.Type,
        in controller: UIViewController
    ) -> Found? {
        if let found = controller as? Found {
            return found
        }
        return controller.children.lazy.compactMap { self.first(type, in: $0) }.first
    }

    func popToRoot(in tabs: UITabBarController) throws {
        let selected = try XCTUnwrap(tabs.selectedViewController)
        let stack = try XCTUnwrap(first(UINavigationController.self, in: selected))
        stack.popToRootViewController(animated: false)
    }

    /// 系統收起分頁列的做法不只一種：標成隱藏、變透明、移到畫面外。
    func isBarShown(_ tabs: UITabBarController) -> Bool {
        let bar = tabs.tabBar
        let isOnScreen = bar.frame.minY < tabs.view.bounds.maxY
        return !tabs.isTabBarHidden && !bar.isHidden && bar.alpha > 0 && isOnScreen
    }

    /// 最多等十秒；等不到就往下走，讓後面的斷言講哪裡不對。
    func waitUntil(_ isDone: () -> Bool) async throws {
        for _ in 0 ..< 100 where !isDone() {
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
