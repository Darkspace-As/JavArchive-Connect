import XCTest

final class FirstLaunchTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func homeTab(_ section: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: "home.tab.\(section)")
            .firstMatch
    }

    func testGuestHomeUsesRepositoryAndPreservesLibraryNavigation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-home-ui-force-online"]
        app.launch()

        XCTAssertTrue(app.staticTexts["home.title"].waitForExistence(timeout: 15))
        XCTAssertTrue(homeTab("recommended", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["home.state.unavailable"].waitForExistence(timeout: 10))
        let onlineItems = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "home.item."))
        XCTAssertEqual(onlineItems.count, 0)
        XCTAssertEqual(app.tabBars.buttons.count, 3)

        app.buttons["home.search"].tap()
        XCTAssertTrue(app.navigationBars["在线搜索"].waitForExistence(timeout: 5))
        let query = app.textFields["online.search.query"]
        XCTAssertTrue(query.waitForExistence(timeout: 5))
        let unavailableSource = app.descendants(matching: .any)
            .matching(identifier: "online.search.source.unavailable").firstMatch
        XCTAssertTrue(unavailableSource.waitForExistence(timeout: 10))
        query.tap()
        query.typeText("NO-LIVE-SOURCE")
        app.buttons["online.search.submit"].tap()
        let unavailableSearch = app.descendants(matching: .any)
            .matching(identifier: "online.search.state.unavailable").firstMatch
        XCTAssertTrue(unavailableSearch.waitForExistence(timeout: 10))
        let searchItems = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "online.search.item."))
        XCTAssertEqual(searchItems.count, 0)
        app.tabBars.buttons["本地"].tap()
        XCTAssertTrue(app.buttons["local.library"].waitForExistence(timeout: 10))
        app.buttons["local.library"].tap()
        XCTAssertTrue(app.navigationBars["资料库"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["reference.add"].waitForExistence(timeout: 5))
        app.buttons["reference.add"].tap()
        XCTAssertTrue(app.navigationBars["新增资料"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["标题"].exists)
        XCTAssertTrue(app.textFields["编号"].exists)
        app.buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["资料库"].waitForExistence(timeout: 5))
    }

    func testExtensionTabsFailClosedWithoutVerifiedSource() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-home-ui-force-online"]
        app.launch()
        XCTAssertTrue(homeTab("recommended", in: app).waitForExistence(timeout: 10))

        homeTab("rankings", in: app).tap()
        let rankingUnavailable = app.descendants(matching: .any)
            .matching(identifier: "home.rankings.unavailable").firstMatch
        XCTAssertTrue(rankingUnavailable.waitForExistence(timeout: 10))

        homeTab("hotReviews", in: app).tap()
        let reviewsUnavailable = app.descendants(matching: .any)
            .matching(identifier: "home.hotReviews.unavailable").firstMatch
        XCTAssertTrue(reviewsUnavailable.waitForExistence(timeout: 10))

        homeTab("footprints", in: app).tap()
        XCTAssertTrue(app.switches["home.footprints.toggle"].waitForExistence(timeout: 5))
        let emptyFootprints = app.descendants(matching: .any)
            .matching(identifier: "home.footprints.empty").firstMatch
        XCTAssertTrue(emptyFootprints.waitForExistence(timeout: 5))
    }

    func testGuestHomeLoadingEmptyAndErrorStates() throws {
        let cases = [
            ("loading", "home.state.loading"),
            ("empty", "home.state.empty"),
            ("error", "home.state.error")
        ]
        for (state, identifier) in cases {
            let app = XCUIApplication()
            app.launchArguments = ["-home-ui-state", state]
            app.launch()
            XCTAssertTrue(app.staticTexts[identifier].waitForExistence(timeout: 10), "Expected \(state) state")
            if state != "loading" {
                XCTAssertTrue(app.buttons["home.retry"].exists)
            }
            app.terminate()
        }
    }

    func testGuestHomeOfflineStateAndRetry() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-home-ui-force-offline"]
        app.launch()
        XCTAssertTrue(app.staticTexts["home.state.offline"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["home.retry"].exists)
        app.buttons["home.retry"].tap()
        XCTAssertTrue(app.staticTexts["home.state.offline"].exists)
        app.tabBars.buttons["设置"].tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 10))
    }

    func testOptionalAccountEntryDoesNotRequireCredentials() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-home-ui-force-online"]
        app.launch()
        XCTAssertTrue(app.staticTexts["home.title"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.secureTextFields["密码"].exists)
        app.tabBars.buttons["设置"].tap()
        app.buttons["settings.accounts"].tap()
        XCTAssertTrue(app.navigationBars["授权连接"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.javdb.manage"].waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["settings.accounts.boundary.visitor"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["settings.accounts.boundary.authorization"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["settings.accounts.boundary.private"].waitForExistence(timeout: 5))
        // No remote requests or credentials are exercised by this test.
    }

    func testGuestCanOpenPrivateManagementAndLocalExportWithoutCredentials() throws {
        let app = XCUIApplication()
        app.launch()

        app.tabBars.buttons["本地"].tap()
        let personal = app.buttons["local.personal"]
        XCTAssertTrue(personal.waitForExistence(timeout: 10))
        personal.tap()
        XCTAssertTrue(app.navigationBars["个人资料"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["我的收藏"].exists)
        XCTAssertTrue(app.staticTexts["个人清单"].exists)

        app.navigationBars.buttons.firstMatch.tap()
        let knowledge = app.buttons["local.knowledge"]
        XCTAssertTrue(knowledge.waitForExistence(timeout: 10))
        knowledge.tap()
        XCTAssertTrue(app.navigationBars["知识库"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["导出到文件"].exists)
        XCTAssertFalse(app.buttons["导出到文件"].isEnabled)
        XCTAssertTrue(app.secureTextFields["官方连接 API 令牌"].exists)
        // The local export screen is reachable without signing in; no token is entered and no request is sent.
    }

    func testIconPickerAndPrivacySettings() throws {
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["设置"].tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 15))
        app.buttons["settings.appearance"].tap()
        XCTAssertTrue(app.navigationBars["外观"].waitForExistence(timeout: 5))
        let icons = app.buttons["settings.icons"]
        XCTAssertTrue(icons.waitForExistence(timeout: 5))
        icons.tap()
        XCTAssertTrue(app.navigationBars["应用图标"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["淡粉闪电"].waitForExistence(timeout: 5))
        // Simulator does not establish alternate-icon behavior on a signed phone.
    }
}
