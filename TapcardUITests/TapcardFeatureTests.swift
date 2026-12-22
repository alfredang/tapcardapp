import XCTest

final class TapcardFeatureTests: XCTestCase {
    @MainActor
    func testHomeHasCenteredCardAndSeparateLinkedInQR() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launch()
        XCTAssertTrue(app.staticTexts["Jordan Avery"].firstMatch.waitForExistence(timeout:10))
        capture(app, name: "Centered profile card")
        app.swipeUp()
        let linkedin = app.buttons["LinkedIn"].firstMatch
        XCTAssertTrue(linkedin.waitForExistence(timeout:5))
        linkedin.tap()
        XCTAssertTrue(app.staticTexts["Scan to connect on LinkedIn"].waitForExistence(timeout:5))
        app.buttons["WhatsApp"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Scan to chat on WhatsApp"].waitForExistence(timeout:5))
        app.buttons["Card link"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Scan to open my card"].waitForExistence(timeout:5))
        app.buttons["WhatsApp"].firstMatch.tap()
        capture(app, name: "Card and QR")
    }
    @MainActor
    func testExpiredSessionReturnsToSignInWithAReason() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_TEST_TOKEN"] = "expired.session.token"
        app.launch()
        XCTAssertTrue(app.staticTexts["Your session has expired. Please sign in again."]
            .waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Log in"].exists)
        XCTAssertFalse(app.staticTexts["Unauthorized"].exists)
        capture(app, name: "Session expired")
    }
    @MainActor
    func testAppearanceSwitchesBetweenSystemLightAndDark() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launch()
        capture(app, name: "Appearance cards default")
        openSettings(app)
        let dark = app.buttons["Dark"].firstMatch
        if !dark.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(dark.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["System"].firstMatch.isSelected, "System is the default")
        dark.tap()
        capture(app, name: "Appearance settings dark")
        openTab(app, "Cards")
        capture(app, name: "Appearance cards dark")
        openTab(app, "Contacts")
        app.navigationBars.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["New contact"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["updateFromPicture"].waitForExistence(timeout: 5),
                      "Update from a photo or screenshot is on the contact form")
        capture(app, name: "Appearance contact form dark")
        app.buttons["Cancel"].tap()
        openTab(app, "Planner")
        capture(app, name: "Appearance planner dark")
        openTab(app, "Analytics")
        capture(app, name: "Appearance analytics dark")
        openSettings(app)
        app.buttons["Light"].firstMatch.tap()
        capture(app, name: "Appearance settings light")
        app.buttons["System"].firstMatch.tap()
        XCTAssertTrue(app.buttons["System"].firstMatch.isSelected)
    }
    @MainActor
    func testScanAsksWhoseCardAndOffersContacts() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launch()
        XCTAssertTrue(app.staticTexts["Jordan Avery"].firstMatch.waitForExistence(timeout:10))
        app.buttons["Scan a business card"].firstMatch.tap()
        let toContacts = app.buttons["Someone else's — save to Contacts"]
        XCTAssertTrue(toContacts.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["Mine — create a digital card"].exists)
        capture(app, name: "Whose card")
        toContacts.tap()
        capture(app, name: "Scanner opened")
        // The simulator has no camera; the flow still opens the scanner.
        XCTAssertTrue(app.staticTexts["Camera unavailable"].waitForExistence(timeout:5))
        app.buttons["Close"].tap()
        // A signature on a screen: the same camera, in signature mode.
        app.buttons["Scan a business card"].firstMatch.tap()
        let signature = app.buttons["Someone else's — photo of an email signature"]
        XCTAssertTrue(signature.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["Someone else's — from a screenshot"].exists)
        signature.tap()
        XCTAssertTrue(app.staticTexts["Camera unavailable"].waitForExistence(timeout:5))
        app.buttons["Close"].tap()
        openTab(app, "Contacts")
        let capture = app.navigationBars.buttons["Capture a contact"]
        XCTAssertTrue(capture.waitForExistence(timeout:5))
        XCTAssertTrue(app.navigationBars.buttons["Scan a QR code"].exists)
        capture.tap()
        XCTAssertTrue(app.buttons["Scan a business card"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["Photo of an email signature"].exists)
        XCTAssertTrue(app.buttons["Latest screenshot"].exists)
    }
    /// After a photo of a signature or page, drag the frame in to keep just
    /// the contact details; Crop zooms in, Undo goes back to the whole photo.
    @MainActor
    func testCropPhotoBeforeReading() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launchEnvironment["TAPCARD_DEMO_CAPTURE"] = "1"
        app.launch()
        XCTAssertTrue(app.staticTexts["Jordan Avery"].firstMatch.waitForExistence(timeout:10))
        app.buttons["Scan a business card"].firstMatch.tap()
        let signature = app.buttons["Someone else's — photo of an email signature"]
        XCTAssertTrue(signature.waitForExistence(timeout:5))
        signature.tap()

        let topLeft = app.otherElements["crop.topLeft"]
        let bottomRight = app.otherElements["crop.bottomRight"]
        XCTAssertTrue(topLeft.waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["Use photo"].exists)
        XCTAssertFalse(app.buttons["Crop"].isEnabled, "nothing to crop yet")
        capture(app, name: "Crop frame whole photo")

        // Frame the billing block (a third of the way down the page).
        let page = app.otherElements["photoCrop"]
        let start = topLeft.frame
        topLeft.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.30)))
        bottomRight.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.80, dy: 0.58)))
        XCTAssertGreaterThan(topLeft.frame.minY, start.minY + 50, "the frame moved in")
        XCTAssertTrue(app.buttons["Crop"].isEnabled)
        capture(app, name: "Crop frame on contact details")

        app.buttons["Crop"].tap()
        XCTAssertFalse(app.buttons["Crop"].isEnabled, "the frame is reset to the zoomed photo")
        capture(app, name: "Cropped to contact details")

        app.buttons["Rotate"].tap()
        capture(app, name: "Cropped and rotated")
        app.buttons["Undo"].tap()
        XCTAssertFalse(app.buttons["Undo"].isEnabled)
    }

    @MainActor
    func testSettingsDesignAndSharingPreferences() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launch()
        openSettings(app)
        XCTAssertTrue(app.staticTexts["WhatsApp chats with"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["+65 9123 4567"].exists)
        capture(app, name: "Settings sharing")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Card design'")).firstMatch.tap()
        let rose = app.buttons["Rose colour"]
        XCTAssertTrue(rose.waitForExistence(timeout:5))
        rose.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: rose)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 3), .completed)
        capture(app, name: "Settings card design")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'QR code opens'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["LinkedIn"].firstMatch.waitForExistence(timeout:5))
        app.buttons["LinkedIn"].firstMatch.tap()
        openTab(app, "Cards")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Scan to connect on LinkedIn"].waitForExistence(timeout:5))
    }

    @MainActor
    /// Settings → Contacts: save to iPhone Contacts (on by default) and add everyone now.
    func testSettingsSaveToPhoneContacts() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launch()
        openSettings(app)
        let toggle = app.switches["settings.saveToPhoneContacts"]
        for _ in 0..<6 where !toggle.exists || !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1", "on by default")
        XCTAssertTrue(app.buttons["settings.addAllContacts"].exists)
        capture(app, name: "Settings contacts")
    }

    @MainActor
    func testSettingsDesignGridSelectsTemplate() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launch()
        openSettings(app)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Card design'")).firstMatch.tap()
        let alpine = app.buttons["Alpine, Forest design"]
        XCTAssertTrue(alpine.waitForExistence(timeout: 5))
        for _ in 0..<4 where !alpine.isHittable { app.swipeUp() }
        alpine.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: alpine)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 3), .completed)
        capture(app, name: "Settings design grid")
    }
    @MainActor
    func testGoogleLoginVisibleInConfiguredBuild() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO_AUTH"] = "logIn"
        app.launch()
        XCTAssertTrue(app.buttons["Continue with Google"].waitForExistence(timeout:10))
        capture(app, name: "Google login")
    }
    @MainActor
    func testDesignGalleryAndProfilePhotoPicker() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launch()
        for _ in 0..<4 {
            if app.buttons["Edit"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.buttons["Change profile photo"].waitForExistence(timeout:5))
        app.buttons["Change profile photo"].tap()
        XCTAssertTrue(app.buttons["Choose from Photos"].waitForExistence(timeout:5))
        app.buttons["Choose from Photos"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout:5))
        if app.buttons["Close"].exists { app.buttons["Close"].tap() }
        // The picker's Cancel can vanish between the check and the tap while the
        // sheet animates away: only tap one that is there and hittable.
        for _ in 0..<3 {
            let cancel = app.buttons["Cancel"].firstMatch
            guard cancel.waitForExistence(timeout: 1) else { break }
            if cancel.isHittable { cancel.tap() }
        }
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                             object: app.buttons["Cancel"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed)
        let designs = ["Executive Lines, Corporate design", "Orbit, Modern design", "Editorial, Minimalist design", "Blueprint, Dark design", "Confetti, Creative design", "Gold Frame, Luxury design", "Ocean Waves, Ocean design", "Alpine, Forest design", "Golden Hour, Sunset design", "Petal Rings, Rose design", "Prism, Indigo design", "Flow, Teal design", "Sunburst, Amber design", "Velocity, Crimson design", "Soft Bloom, Lavender design", "Constellation, Midnight design", "Cloudscape, Sky design", "Dot Studio, Mint design", "Ribbon, Peach design", "Facet, Graphite design"]
        for name in designs {
            let button = app.buttons[name]
            for _ in 0..<14 {
                if button.exists && button.isHittable {
                    let top = app.navigationBars.firstMatch.frame.maxY
                    if button.frame.maxY > app.frame.maxY - 60 { app.swipeUp() }
                    else if button.frame.minY < top + 20 { app.swipeDown() }
                    else { break }
                } else if button.exists && button.frame.maxY < app.frame.midY {
                    app.swipeDown()  // a swipe overshot: it's above the screen
                } else { app.swipeUp() }
            }
            guard button.isHittable else { XCTFail("Design unavailable: " + name); return }
            button.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: button)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 3), .completed, name)
            if name.hasPrefix("Orbit") || name.hasPrefix("Flow") || name.hasPrefix("Facet") {
                capture(app, name: "Design gallery " + name)
            }
        }
        for _ in 0..<18 {
            if app.buttons["Change profile photo"].isHittable { break }
            app.swipeDown()
        }
        capture(app, name: "Selected Facet card")
        // Leave the card editor; Settings is the gear on the Cards tab.
        for _ in 0..<3 where !app.navigationBars.buttons["Settings"].exists {
            if app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap() }
        }
        for _ in 0..<8 where !app.buttons["Settings"].firstMatch.isHittable { app.swipeDown() }
        openSettings(app)
        XCTAssertTrue(app.switches["Log in with Face ID"].waitForExistence(timeout:5))
    }

    @MainActor
    func testGoogleConsentCancellationKeepsLoginUsable() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO_AUTH"] = "logIn"
        app.launch()
        XCTAssertTrue(app.buttons["Continue with Google"].waitForExistence(timeout:10))
        app.buttons["Continue with Google"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let safari = XCUIApplication(bundleIdentifier: "com.apple.SafariViewService")
        if safari.buttons["Cancel"].waitForExistence(timeout:5) {
            safari.buttons["Cancel"].tap()
        } else if springboard.alerts.buttons["Cancel"].exists {
            springboard.alerts.buttons["Cancel"].tap()
        } else if app.alerts.buttons["Cancel"].exists {
            app.alerts.buttons["Cancel"].tap()
        }
        let enabled = NSPredicate(format: "enabled == true")
        expectation(for: enabled, evaluatedWith: app.buttons["Continue with Google"])
        waitForExpectations(timeout:10)
        XCTAssertTrue(app.buttons["Continue with Google"].isEnabled)
    }

    @MainActor
    func testWhatsAppQRSettingAndCardDesignImages() {
        let app = XCUIApplication()
        app.launchEnvironment["TAPCARD_DEMO"] = "1"
        app.launchEnvironment["TAPCARD_DEMO_WHATSAPP_QR"] = "https://wa.me/qr/K3JX5Q7ZLMUKA1"
        app.launch()
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Scan to add me on WhatsApp"].waitForExistence(timeout:5))
        capture(app, name: "WhatsApp contact QR")
        openSettings(app)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'WhatsApp QR'")).firstMatch
        if !row.waitForExistence(timeout:3) { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout:5))
        row.tap()
        XCTAssertTrue(app.buttons["Read from a screenshot"].waitForExistence(timeout:5))
        capture(app, name: "WhatsApp QR setting")
        app.navigationBars.buttons.firstMatch.tap()
        app.swipeDown()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Card design'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Colour scheme"].waitForExistence(timeout:5))
        capture(app, name: "Card design")
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        // Keep screenshots recoverable even if Xcode's result-bundle transfer stalls.
        let path = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name + ".png")
        do {
            try screenshot.pngRepresentation.write(to: path)
            print("QA_SCREENSHOT_PATH: " + path.path)
        } catch { XCTFail("Couldn't save screenshot: " + error.localizedDescription) }
    }


    /// A tab, on iPhone (bottom tab bar) or iPad (tab bar at the top).
    @MainActor
    private func openTab(_ app: XCUIApplication, _ name: String) {
        let inTabBar = app.tabBars.buttons[name]
        if inTabBar.waitForExistence(timeout: 2) { inTabBar.tap(); return }
        app.buttons[name].firstMatch.tap()
    }

    /// Settings is the gear at the top of every tab (1.7.0).
    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        let gear = app.navigationBars.buttons["Settings"].firstMatch
        if gear.waitForExistence(timeout: 3) { gear.tap(); return }
        app.buttons["Settings"].firstMatch.tap()
    }
}
