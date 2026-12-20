import XCTest

/// 暫時的：走一遍支援對話並截圖，不送出任何訊息。看完就刪。
final class SupportShots: XCTestCase {
    private let app = XCUIApplication()

    private func shot(_ name: String) {
        let item = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        item.name = name
        item.lifetime = .keepAlways
        add(item)
    }

    private func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments = ["-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"] + extra
        app.launch()
        sleep(3)
    }

    /// 進設定、捲到「支援對話」那列停在畫面中間
    private func openSettings() -> XCUIElement {
        let settings = app.buttons["home-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        sleep(1)
        let row = button("支援對話")
        var tries = 0
        while !(row.exists && row.isHittable && row.frame.midY < app.frame.height * 0.7), tries < 40 {
            app.swipeUp(velocity: .slow)
            tries += 1
        }
        return row
    }

    func test1WalkThrough() {
        continueAfterFailure = false
        launch()
        shot("0-launch")
        let row = openSettings()
        shot("1-settings")
        row.tap()
        sleep(2)
        shot("2-list")
        let new = button("回報新問題")
        XCTAssertTrue(new.waitForExistence(timeout: 5))
        new.tap()
        sleep(2)
        shot("3-chat")
        let field = app.descendants(matching: .any)
            .matching(NSPredicate(format: "elementType IN {49, 52}")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        sleep(1)
        field.typeText("錄到一半接電話，回來之後\n按繼續錄沒有反應")
        sleep(1)
        shot("4-typing")
        let send = button("傳送")
        XCTAssertTrue(send.isEnabled)
        XCTAssertTrue(button("附上截圖").exists)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3), "軟體鍵盤要真的升起來")
        XCTAssertLessThanOrEqual(send.frame.maxY, keyboard.frame.minY, "輸入列要在鍵盤上面")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(2)
        shot("5-back-list")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(2)
        shot("6-back-settings")
    }

    /// 有未讀時那一列的樣子（啟動參數蓋掉未讀數，不連網）
    func test2Badge() {
        launch(["-supportChat.unread.misay", "<integer>2</integer>"])
        _ = openSettings()
        shot("7-badge")
        XCTAssertTrue(button("2 則新回覆").exists)
    }

    /// 錄音中看得到哪些入口
    func test3Recording() {
        launch()
        let record = app.buttons["開始錄音"]
        if record.waitForExistence(timeout: 5) {
            record.tap()
        }
        sleep(4)
        shot("8-recording")
        print("SETTINGS_WHILE_RECORDING", app.buttons["home-settings"].exists)
    }
}
