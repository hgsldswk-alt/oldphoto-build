import XCTest

final class FlowUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testOpenDirectlyToFinderThenScanAndEditFrames() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-album", "-demo-empty", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let shutter = app.buttons["finder-shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 8))
        let enabled = NSPredicate(format: "enabled == true")
        expectation(for: enabled, evaluatedWith: shutter)
        waitForExpectations(timeout: 6)
        shutter.tap()
        let tray = app.buttons["finder-library"]
        XCTAssertTrue(tray.exists)
        let status = app.staticTexts["finder-status"]
        let pattern = NSPredicate(format: "label == %@", "4 photos scanned")
        expectation(for: pattern, evaluatedWith: status)
        waitForExpectations(timeout: 12)
        tray.tap()
        let album = app.buttons["album-row"].firstMatch
        XCTAssertTrue(album.waitForExistence(timeout: 5))
        album.tap()
        let tile = app.buttons["photo-tile"].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.tap()
        XCTAssertTrue(app.buttons["edit-frame"].waitForExistence(timeout: 5))
        app.buttons["edit-frame"].tap()
        XCTAssertTrue(app.buttons["crop-done"].waitForExistence(timeout: 5))
        app.buttons["crop-done"].tap()
        XCTAssertTrue(app.buttons["share-comparison"].exists)
    }

    func testSuggestedYearNeedsConfirmation() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-album", "-shot-detail"]
        app.launch()
        let suggestion = app.buttons["confirm-year"]
        XCTAssertTrue(suggestion.waitForExistence(timeout: 9))
        suggestion.tap()
        XCTAssertTrue(app.buttons["edit-date"].waitForExistence(timeout: 4))
        XCTAssertFalse(suggestion.exists)
    }

    func testFreeFeaturePreviewCanBeCancelledAndThenUsedOnlyOnce() {
        let app = onboardingApp(["-shot-library", "-skip-paywall"])
        app.launch()
        let statistics = app.buttons["library-statistics"]
        XCTAssertTrue(statistics.waitForExistence(timeout: 10))
        statistics.tap()
        let prompt = app.alerts["Use this Premium feature free once"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        prompt.buttons["Cancel"].tap()

        statistics.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        prompt.buttons["Continue"].tap()
        let sheet = app.navigationBars["Scan statistics"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 4))
        sheet.buttons["Done"].tap()

        statistics.tap()
        XCTAssertTrue(app.staticTexts["paywall-title"].waitForExistence(timeout: 4))
        app.terminate()
        app.launch()
        XCTAssertTrue(statistics.waitForExistence(timeout: 9))
        statistics.tap()
        XCTAssertTrue(app.staticTexts["paywall-title"].waitForExistence(timeout: 4))
    }

    func testFreeFileExportAndColorHaveIndependentOffers() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-album", "-shot-detail", "-skip-paywall", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let actions = app.buttons["detail-actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 9))
        XCTAssertFalse(app.sliders["strength"].exists)
        actions.tap()
        let export = app.buttons["export-full"]
        XCTAssertTrue(export.waitForExistence(timeout: 4))
        export.tap()
        let prompt = app.alerts["Use this Premium feature free once"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        prompt.buttons["Cancel"].tap()
        let restore = app.buttons["restore-preview"]
        restore.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        prompt.buttons["Continue"].tap()
        let slider = app.sliders["strength"]
        XCTAssertTrue(slider.waitForExistence(timeout: 4))
        slider.adjust(toNormalizedSliderPosition: 0.3)
        app.buttons["Apply restoration"].tap()

        XCTAssertTrue(restore.waitForExistence(timeout: 9))
        restore.tap()
        let close = app.buttons["paywall-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        close.tap()
        actions.tap()
        export.tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
    }

    func testAIEnlargeFreeOnceThenPaywall() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-album", "-shot-detail", "-skip-paywall", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let actions = app.buttons["detail-actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 9))
        actions.tap()
        let enlarge = app.buttons["export-ai-enlarge"]
        XCTAssertTrue(enlarge.waitForExistence(timeout: 4))
        enlarge.tap()
        let prompt = app.alerts["Use this Premium feature free once"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        prompt.buttons["Continue"].tap()
        let result = app.descendants(matching: .any).matching(identifier: "enlarge-result").firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 90), "AI enlarge should finish and show before/after")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "ai-enlarge-result"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(app.buttons["enlarge-share"].exists)
        app.buttons["enlarge-close"].tap()
        XCTAssertTrue(app.buttons["ai-enlarge-chip"].waitForExistence(timeout: 6))
        let entry = XCTAttachment(screenshot: app.screenshot()); entry.name = "ai-enlarge-entry"; entry.lifetime = .keepAlways; add(entry)
        XCTAssertTrue(actions.waitForExistence(timeout: 9))
        actions.tap()
        enlarge.tap()
        XCTAssertTrue(app.buttons["paywall-close"].waitForExistence(timeout: 6))
    }

    func testOverQuotaPhotosAndAlbumsRemainEditableButNewImportShowsPaywall() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-album", "-skip-paywall"]
        app.launch()
        let tray = app.buttons["finder-library"]
        XCTAssertTrue(tray.waitForExistence(timeout: 9))
        tray.tap()
        let albums = app.buttons.matching(identifier: "album-row")
        XCTAssertTrue(albums.element(boundBy: 1).waitForExistence(timeout: 5))
        albums.element(boundBy: 1).tap()
        let photo = app.buttons["photo-tile"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        photo.tap()
        XCTAssertTrue(app.buttons["edit-frame"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["edit-date"].exists)

        app.terminate()
        app.launch()
        let photoImport = app.buttons["finder-import"]
        XCTAssertTrue(photoImport.waitForExistence(timeout: 9))
        photoImport.tap()
        XCTAssertTrue(app.staticTexts["paywall-title"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testWelcomePaywallAppearsOnlyOnce() {
        let app = onboardingApp(["-demo-empty"])
        app.launch()
        let close = app.buttons["paywall-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 9))
        XCTAssertEqual(close.label, "Continue with Free")
        XCTAssertFalse(app.buttons["finder-shutter"].exists)
        XCTAssertTrue(app.buttons["buy-premium"].exists)
        XCTAssertTrue(app.buttons["restore-purchases"].exists)
        close.tap()
        let finder = app.buttons["finder-shutter"]
        XCTAssertTrue(finder.waitForExistence(timeout: 6))

        app.terminate()
        app.launch()
        XCTAssertTrue(finder.waitForExistence(timeout: 9))
        XCTAssertFalse(close.exists)
    }

    func testWelcomePaywallIsSkippedForLegacyAndPurchasedUsers() {
        for flag in ["-demo-legacy", "-demo-pro", "-skip-paywall"] {
            let app = onboardingApp(["-demo-empty", flag])
            app.launch()
            XCTAssertTrue(app.buttons["finder-shutter"].waitForExistence(timeout: 9), flag)
            XCTAssertFalse(app.buttons["paywall-close"].exists, flag)
            app.terminate()
        }
    }

    private func onboardingApp(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-album", "-ui-test-onboarding", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        app.launchEnvironment["OLDPHOTO_UI_DEFAULTS"] = "OldPhotoUITests." + UUID().uuidString
        return app
    }

    func testDeniedCameraOffersImportWithoutReads() {
        let app = XCUIApplication()
        app.launchArguments = ["-camera-denied"]
        app.launch()
        XCTAssertTrue(app.buttons["denied-import"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["finder-library"].exists)
    }
}
