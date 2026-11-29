import XCTest

final class FirstLaunchTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOfflineHomeAndLibraryNavigation() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["home.title"].waitForExistence(timeout:15))
        XCTAssertTrue(app.buttons["home.section.推荐"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["home.search"].waitForExistence(timeout:10))
        app.buttons["home.search"].tap()
        let field = app.textFields["home.sampleSearch"]
        XCTAssertTrue(field.waitForExistence(timeout:5))
        field.tap()
        field.typeText("DEMO-A01\n")
        XCTAssertTrue(app.staticTexts["城市建筑图鉴"].waitForExistence(timeout:5))
        app.terminate()
        app.launch()
        XCTAssertEqual(app.tabBars.buttons.count, 3)
        app.tabBars.buttons["本地"].tap()
        XCTAssertTrue(app.buttons["local.library"].waitForExistence(timeout:10))
        app.buttons["local.library"].tap()
        XCTAssertTrue(app.navigationBars["资料库"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["reference.add"].waitForExistence(timeout:5))
        app.buttons["reference.add"].tap()
        XCTAssertTrue(app.navigationBars["新增资料"].waitForExistence(timeout:5))
        XCTAssertTrue(app.textFields["标题"].exists)
        XCTAssertTrue(app.textFields["编号"].exists)
        app.buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["资料库"].waitForExistence(timeout:5))
    }

    func testSyntheticDetailAndCreatorNavigation() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["home.search"].waitForExistence(timeout:10))
        app.buttons["home.search"].tap()
        let field = app.textFields["home.sampleSearch"]
        XCTAssertTrue(field.waitForExistence(timeout:15))
        field.tap()
        field.typeText("DEMO-A01\n")

        let example = app.buttons["preview.entry.DEMO-A01"]
        XCTAssertTrue(example.waitForExistence(timeout:5))
        example.tap()
        XCTAssertTrue(app.navigationBars["演示详情"].waitForExistence(timeout:5))

        let save = app.buttons["preview.save"]
        for _ in 0..<5 where !save.isHittable { app.swipeUp() }
        XCTAssertTrue(save.isHittable)
        save.tap()
        let savedMessage = app.staticTexts["已保存到本机资料库。"]
        let duplicateMessage = app.staticTexts["这条演示资料已存在，未覆盖。"]
        XCTAssertTrue(savedMessage.waitForExistence(timeout:5) || duplicateMessage.waitForExistence(timeout:5))

        let creator = app.buttons["preview.creatorLink"]
        for _ in 0..<5 where !creator.isHittable { app.swipeDown() }
        XCTAssertTrue(creator.isHittable)
        creator.tap()
        XCTAssertTrue(app.navigationBars["创作者资料"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["林间工作室"].exists)
    }

    func testGuestHomeDoesNotRequireConnection() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["home.title"].waitForExistence(timeout:15))
        XCTAssertTrue(app.staticTexts["home.guest.notice"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["preview.entry.DEMO-F06"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["home.javdb"].exists)
        XCTAssertFalse(app.secureTextFields["密码"].exists)
        app.buttons["home.section.排行榜"].tap()
        XCTAssertTrue(app.staticTexts["演示评分榜"].waitForExistence(timeout:5))
        app.tabBars.buttons["设置"].tap()
        app.buttons["settings.accounts"].tap()
        XCTAssertTrue(app.navigationBars["授权连接"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["home.javdb.manage"].waitForExistence(timeout:5))
        // No remote requests or credentials are exercised by this test.
    }

    func testIconPickerAndPrivacySettings() throws {
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["设置"].tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout:15))
        app.buttons["settings.appearance"].tap()
        XCTAssertTrue(app.navigationBars["外观"].waitForExistence(timeout:5))
        let icons = app.buttons["settings.icons"]
        XCTAssertTrue(icons.waitForExistence(timeout:5))
        icons.tap()
        XCTAssertTrue(app.navigationBars["应用图标"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["淡粉闪电"].waitForExistence(timeout:5))
        // Simulator does not establish alternate-icon behavior on a signed phone.
    }
}
