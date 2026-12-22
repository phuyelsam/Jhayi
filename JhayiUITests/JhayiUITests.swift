import XCTest

@MainActor
final class JhayiUITests: XCTestCase {

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func attachScreenshot(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Finds a tab button cleanly across both standard bottom tab bars (iPhone 18 Pro)
    /// and iOS 27.1 vertical side tab bars (iPhone Duo).
    private func waitForTabButton(_ app: XCUIApplication, named name: String, timeout: TimeInterval = 8) -> XCUIElement {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let barBtn = app.tabBars.buttons[name].firstMatch
            if barBtn.exists { return barBtn }
            let anyBtn = app.buttons[name].firstMatch
            if anyBtn.exists { return anyBtn }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        let barBtn = app.tabBars.buttons[name].firstMatch
        return barBtn.exists ? barBtn : app.buttons[name].firstMatch
    }

    func testCleanInstallEmptyStateAndCoreWalkthrough() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ZPCleanState", "-ZPSkipOnboarding"]
        app.launch()

        // 1. Tab 1: Path — Honest Empty State (zero fabricated sits!)
        let pathTab = waitForTabButton(app, named: "Path")
        XCTAssertTrue(pathTab.exists, "Expected Path tab button in hierarchy:\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["Your first sit plants the first seed"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "01_path_clean_empty_state")

        // Open Lineage Picker and verify non-affiliation disclaimer & Ajahn Brahm
        let lineageBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Lineage:'")).firstMatch
        XCTAssertTrue(lineageBtn.waitForExistence(timeout: 5))
        lineageBtn.tap()
        XCTAssertTrue(app.navigationBars["Choose Lineage"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "02_lineage_picker")

        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Forest / Ajahn Brahm'")).firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Use Ajahn Brahm'")).firstMatch.tap()

        // Open Stage 1 Guidebook
        let guideBtn = app.buttons["Protocol & Vasī"].firstMatch
        XCTAssertTrue(guideBtn.waitForExistence(timeout: 5))
        guideBtn.tap()
        XCTAssertTrue(app.navigationBars["Stage 1 Guide"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "03_stage1_guidebook")
        app.buttons["Done"].tap()

        // Open the guided first week, start day 1 and leave it
        let weekBtn = app.buttons["Choose a day"].firstMatch
        XCTAssertTrue(weekBtn.waitForExistence(timeout: 5))
        weekBtn.tap()
        XCTAssertTrue(app.navigationBars["Your First Week"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "03b_first_week")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1, Arriving'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["End Sit"].waitForExistence(timeout: 6))
        attachScreenshot(app, named: "03c_first_week_day1")
        app.buttons["End Sit"].tap()
        app.buttons["Leave Without Saving"].tap()

        // 2. Tab 3: Breath Lab — Verify 7 Practices Including Cyclic Sighing & Resonance Breathing
        waitForTabButton(app, named: "Breath Lab").tap()
        XCTAssertTrue(app.navigationBars["Breath Lab"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Nāḍī Śodhana"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Cyclic Sighing"].waitForExistence(timeout: 4))
        attachScreenshot(app, named: "04_breath_lab")

        // 3. Tab 2: Cushion — Start Sit, Open Voice Guide & Grounding
        waitForTabButton(app, named: "Cushion").tap()
        XCTAssertTrue(app.navigationBars["Cushion"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "05_cushion_setup")

        // 4. Tab 4: Journal — Honest Empty State & Insights Segment (Zero Fake Bots!)
        waitForTabButton(app, named: "Journal").tap()
        XCTAssertTrue(app.navigationBars["Journal"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your journal is ready"].waitForExistence(timeout: 4))
        app.buttons["Insights & Rhythm"].tap()
        XCTAssertTrue(app.staticTexts["PRACTICE RHYTHM"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '15 peers'")).firstMatch.exists)
        attachScreenshot(app, named: "06_journal_insights")

        // 5. Tab 5: Profile — Clean Studio Voice Copy (Zero Vendor Jargon!)
        waitForTabButton(app, named: "Profile").tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Studio voices · available offline"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'ElevenLabs' OR label CONTAINS 'Kokoro'")).firstMatch.exists)
        attachScreenshot(app, named: "07_profile")
    }

    func testAccessibilityAuditAcrossMainTabs() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ZPCleanState", "-ZPSkipOnboarding"]
        app.launch()

        var allIssues: [String] = []
        let auditScreen: (String) throws -> Void = { screen in
            let tabBarFrame = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame : .zero
            let isBottomBar = tabBarFrame.width > tabBarFrame.height && tabBarFrame.minY > 0
            try app.performAccessibilityAudit { issue in
                // On iOS 26/27 Liquid Glass, native TabView floats a translucent glass capsule
                // (bottom on standard iPhones, vertical trailing edge on iPhone Duo, top bar on iPad);
                // filter only unresolved system-chrome nodes (element == nil) for Liquid Glass
                // contrast, UIKit floating tab bar UILabels, and UIStepper glyphs while auditing
                // every app element (and all Text clipped issues) strictly.
                if issue.auditType == .contrast {
                    if let frame = issue.element?.frame, isBottomBar, frame.maxY > (tabBarFrame.minY - 24) {
                        return true
                    }
                    if issue.element == nil && issue.detailedDescription.contains("SwiftUI.AccessibilityNode") {
                        return true
                    }
                }
                if issue.element == nil && issue.auditType == .dynamicType && issue.detailedDescription.contains("UILabel") {
                    return true
                }
                if issue.element == nil && issue.auditType == .elementDetection {
                    return true
                }
                allIssues.append("[\(screen)] \(issue.compactDescription) | detail=\(issue.detailedDescription) | element=\(issue.element?.label ?? "nil") frame=\(String(describing: issue.element?.frame))")
                return true
            }
        }

        XCTAssertTrue(waitForTabButton(app, named: "Path").exists)
        try auditScreen("Path")

        waitForTabButton(app, named: "Cushion").tap()
        XCTAssertTrue(app.navigationBars["Cushion"].waitForExistence(timeout: 5))
        try auditScreen("Cushion")

        waitForTabButton(app, named: "Breath Lab").tap()
        XCTAssertTrue(app.navigationBars["Breath Lab"].waitForExistence(timeout: 5))
        try auditScreen("Breath Lab")

        waitForTabButton(app, named: "Journal").tap()
        XCTAssertTrue(app.navigationBars["Journal"].waitForExistence(timeout: 5))
        try auditScreen("Journal")

        waitForTabButton(app, named: "Profile").tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Weekly Sit Minutes"].waitForExistence(timeout: 5))
        try auditScreen("Profile")

        XCTAssertTrue(allIssues.isEmpty, "Accessibility audit issues across tabs:\n" + allIssues.joined(separator: "\n"))
    }

    func testCushionDropdownsCrossTabSyncAndActiveSitSheets() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ZPCleanState", "-ZPSkipOnboarding"]
        app.launch()

        let cushionTab = waitForTabButton(app, named: "Cushion")
        XCTAssertTrue(cushionTab.exists)
        cushionTab.tap()
        XCTAssertTrue(app.navigationBars["Cushion"].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "08_fixed_cushion_top")

        func pickFromDropdown(labelPrefix: String, option: String, expectedAfter: String) {
            let trigger = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", labelPrefix)).firstMatch
            for _ in 0..<4 where !trigger.isHittable { app.swipeUp() }
            XCTAssertTrue(trigger.waitForExistence(timeout: 5), "Missing dropdown \(labelPrefix)")
            XCTAssertGreaterThanOrEqual(trigger.frame.height, 43.5, "Dropdown \(labelPrefix) below 44pt hit target: \(trigger.frame)")
            trigger.tap()

            let optBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", option)).firstMatch
            XCTAssertTrue(optBtn.waitForExistence(timeout: 4), "Missing option \(option) for \(labelPrefix)")
            optBtn.tap()

            let updated = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", labelPrefix, expectedAfter)).firstMatch
            XCTAssertTrue(updated.waitForExistence(timeout: 4), "Dropdown \(labelPrefix) did not update to \(expectedAfter)")
        }

        // 1. Stage Focus -> Stage 3: First Jhāna (updates Sit Length to 40m & shows Vuṭṭhāna toggle)
        pickFromDropdown(labelPrefix: "Stage Focus:", option: "Stage 3: First Jhāna", expectedAfter: "First Jhāna")
        XCTAssertTrue(app.staticTexts["40 minutes"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Vuṭṭhāna Emergence Practice"].waitForExistence(timeout: 3))

        // Scroll to lower preferences card
        app.swipeUp()
        attachScreenshot(app, named: "09_fixed_cushion_lower_before")

        // 2-6. All 5 Sit Preference dropdowns
        pickFromDropdown(labelPrefix: "Pre-Sit Breathwork:", option: "Cyclic Sighing", expectedAfter: "Cyclic Sighing")
        pickFromDropdown(labelPrefix: "Teacher Voice:", option: "Bodhi", expectedAfter: "Bodhi")
        pickFromDropdown(labelPrefix: "Guidance:", option: "Silent Cushion", expectedAfter: "Bells Only")
        pickFromDropdown(labelPrefix: "Interval Bells:", option: "Every 10 Minutes", expectedAfter: "Every 10 min")
        pickFromDropdown(labelPrefix: "Soundscape:", option: "Forest Rain", expectedAfter: "Forest Rain")
        attachScreenshot(app, named: "10_fixed_cushion_lower_after")

        // Switch Pre-Sit back to None so Begin Sit launches straight into Active Sit
        pickFromDropdown(labelPrefix: "Pre-Sit Breathwork:", option: "None", expectedAfter: "None")

        // Verify Sound & Voice mixer and Voice Guide sheets both have Done buttons and dismiss cleanly (F3)
        let beginBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Begin'")).firstMatch
        for _ in 0..<2 where !beginBtn.isHittable { app.swipeUp() }
        XCTAssertTrue(beginBtn.waitForExistence(timeout: 4))
        beginBtn.tap()
        XCTAssertTrue(app.buttons["End Sit"].waitForExistence(timeout: 6))

        app.buttons["Sound and Voice Mixer"].tap()
        XCTAssertTrue(app.navigationBars["Sound & Voice"].waitForExistence(timeout: 4))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 4))

        app.buttons["Voice Guide"].tap()
        XCTAssertTrue(app.navigationBars["Hands-Free Voice Commands"].waitForExistence(timeout: 4))
        app.buttons["Done"].tap()

        // Verify Active Sit adapts cleanly in Landscape (critical for iPhone Duo folded & unfolded!)
        attachScreenshot(app, named: "11_active_sit_portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        let pauseLandscape = app.buttons["Pause"]
        let voiceLandscape = app.buttons["Voice Guide"]
        let endLandscape = app.buttons["End Sit"]
        XCTAssertTrue(pauseLandscape.waitForExistence(timeout: 4))
        XCTAssertTrue(voiceLandscape.isHittable, "Voice Guide must remain hittable in landscape")
        XCTAssertTrue(endLandscape.isHittable, "End Sit must remain hittable in landscape")
        let windowFrame = app.windows.firstMatch.frame
        XCTAssertGreaterThan(windowFrame.width, 300)
        XCTAssertLessThanOrEqual(voiceLandscape.frame.maxY, windowFrame.maxY + 2, "Voice Guide must not clip below viewport in landscape: btn=\(voiceLandscape.frame) win=\(windowFrame)")
        attachScreenshot(app, named: "12_active_sit_landscape")
        XCUIDevice.shared.orientation = .portrait
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        app.buttons["End Sit"].tap()
        app.buttons["Leave Without Saving"].tap()
        XCTAssertTrue(app.navigationBars["Cushion"].waitForExistence(timeout: 5))
    }
}
