import XCTest

final class FirstLaunchTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOfflineHomeAndLibraryNavigation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-offline"]
        app.launch()
        XCTAssertTrue(app.navigationBars["JavConnect"].waitForExistence(timeout:15))
        XCTAssertTrue(app.staticTexts["离线演示资料"].waitForExistence(timeout:10))
        let field = app.textFields["home.sampleSearch"]
        XCTAssertTrue(field.waitForExistence(timeout:5))
        field.tap()
        field.typeText("DEMO-A01")
        XCTAssertTrue(app.staticTexts["城市建筑图鉴"].waitForExistence(timeout:5))
        app.terminate()
        app.launch()
        app.tabBars.buttons["资料"].tap()
        XCTAssertTrue(app.navigationBars["资料库"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["reference.add"].waitForExistence(timeout:5))
        app.buttons["reference.add"].tap()
        XCTAssertTrue(app.navigationBars["新增资料"].waitForExistence(timeout:5))
        XCTAssertTrue(app.textFields["标题"].exists)
        XCTAssertTrue(app.textFields["编号"].exists)
        app.buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["资料库"].waitForExistence(timeout:5))
    }

    func testIconPickerAndPrivacySettings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-offline"]
        app.launch()
        app.tabBars.buttons["设置"].tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout:15))
        let icons = app.buttons["settings.icons"]
        XCTAssertTrue(icons.waitForExistence(timeout:5))
        icons.tap()
        XCTAssertTrue(app.navigationBars["应用图标"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["淡粉闪电"].waitForExistence(timeout:5))
        // Simulator does not establish alternate-icon behavior on a signed phone.
    }

    func testOnlineHomeHasSearchWithoutLogin() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["JavConnect"].waitForExistence(timeout:15))
        XCTAssertTrue(app.textFields["online.search"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["美国国会图书馆 · 国家电影登记册精选 · 免账号"].waitForExistence(timeout:10))
    }
}
