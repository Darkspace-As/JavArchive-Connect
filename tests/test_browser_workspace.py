"""Real browser tests, opt-in outside the browser CI job."""
import os

import pytest

from javconnect.sdk import Record, StoragePolicy
from test_storage import store
from test_web_workspace import server_for


@pytest.mark.skipif(os.getenv("JAVCONNECT_BROWSER_TEST") != "1", reason="Browser test job only")
@pytest.mark.parametrize("engine", ["chromium", "webkit"])
def test_public_workspace_browser(store, engine):
    from playwright.sync_api import sync_playwright, expect

    store.save(tuple(Record("fixture", f"M-{i:02}", f"Museum {i:02}") for i in range(26)),
               policy=StoragePolicy.SAVE, guest_visible=True)
    store.save((Record("fixture", "PRIVATE", "Museum Private"),), policy=StoragePolicy.SAVE)
    with server_for(store) as base, sync_playwright() as playwright:
        browser = getattr(playwright, engine).launch()
        try:
            page = browser.new_page(viewport={"width": 390, "height": 844}, color_scheme="dark")
            errors = []
            page.on("pageerror", lambda error: errors.append(str(error)))
            page.goto(base)
            expect(page.locator("#home-count")).to_have_text("已公开 26 条本地资料")
            page.locator('[data-view="search"]').click()
            expect(page.locator("#results .result")).to_have_count(24)
            page.locator("#page-size").select_option("12")
            expect(page.locator("#results .result")).to_have_count(12)
            page.locator("#next").click()
            expect(page.locator("#page-label")).to_contain_text("13–24 / 26")
            page.locator("#prev").click()
            expect(page.locator("#page-label")).to_contain_text("1–12 / 26")
            page.locator("#q").fill("Museum 00")
            page.locator("#search button[type=submit], #search button.primary").click()
            expect(page.locator("#results .result")).to_have_count(1)
            page.locator("#results .result").click()
            expect(page.locator("#detail")).to_be_visible()
            expect(page.locator("#title")).to_have_text("Museum 00")
            page.locator("#close").click()
            expect(page.locator("#detail")).not_to_be_visible()
            page.locator("#q").fill("Private")
            page.locator("#search button.primary").click()
            expect(page.locator("#status")).to_contain_text("未找到")
            page.locator("#recent").get_by_role("button", name="Museum 00", exact=True).click()
            expect(page.locator("#results .result")).to_have_count(1)
            page.locator("#clear-history").click()
            expect(page.locator("#recent button")).to_have_count(0)
            page.locator("#clear-query").click()
            expect(page.locator("#results .result")).to_have_count(12)
            page.route("**/search?*", lambda route: route.fulfill(status=503, body="unavailable"))
            page.locator("#search button.primary").click()
            expect(page.locator("#retry")).to_be_visible()
            page.unroute("**/search?*")
            page.locator("#retry").click()
            expect(page.locator("#results .result")).to_have_count(12)
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
            page.locator('[data-view="about"]').click()
            expect(page.locator("#version")).to_contain_text("本机服务正常")
            page.go_back()
            expect(page.locator("#search-view")).to_be_visible()
            page.reload()
            expect(page.locator("#recent button")).to_have_count(0)
            assert not errors
        finally:
            browser.close()
