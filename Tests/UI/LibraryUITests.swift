import XCTest

final class LibraryUITests: XCTestCase {
    func testGameplayFitsScreenAndWakesAfterIdle() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview", "--paused-game"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let game = app.buttons["game-sf2"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        game.tap()
        app.buttons["play-selected"].tap()
        // The simulator can have a hardware controller attached. Explicitly
        // enable the touch pad before exercising its idle behaviour.
        app.buttons["settings-resume"].tap()
        app.buttons["game-controls"].tap()
        let toggle = app.switches["Touch controls"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if (toggle.value as? String) != "1" { toggle.tap() }
        app.buttons["controls-done"].tap()

        let viewport = app.descendants(matching: .any).matching(identifier: "game-viewport").firstMatch
        let stick = app.descendants(matching: .any).matching(identifier: "pad-stick").firstMatch
        let action = app.descendants(matching: .any).matching(identifier: "pad-1").firstMatch
        // iOS 27 can finish resuming the game after the 5-second overlay
        // timeout. A tap must restore the pad before checking its layout.
        if !action.waitForExistence(timeout: 3) {
            viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        XCTAssertEqual(viewport.frame.width, app.frame.width, accuracy: 2)
        verifyPortraitInsets(app, viewport)
        XCTAssertLessThanOrEqual(action.frame.maxY, app.frame.maxY - 10)
        XCTAssertLessThanOrEqual(stick.frame.maxY, app.frame.maxY - 10)
        XCTAssertLessThan(viewport.frame.height, app.frame.height - 220)
        let coin = app.buttons["COIN"]
        XCTAssertGreaterThanOrEqual(coin.frame.minY, viewport.frame.maxY - 2)
        XCTAssertGreaterThanOrEqual(stick.frame.minY, coin.frame.maxY - 2)
        XCTAssertLessThan(stick.frame.minY - coin.frame.maxY, 85)
        let menuY = app.buttons["game-settings"].frame.midY

        let centre = CGVector(dx: 0.5, dy: 0.5)
        viewport.coordinate(withNormalizedOffset: centre).tap()
        action.press(forDuration: 6)
        XCTAssertTrue(action.isHittable)
        XCTAssertTrue(stick.isHittable)
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            !stick.exists && !action.exists &&
            app.buttons["game-settings"].exists &&
            app.buttons["game-controls"].exists &&
            app.buttons["game-exit"].exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 12), .completed)
        // Persistent toolbar controls stay available when the pad fades.
        XCTAssertTrue(app.buttons["game-settings"].exists)
        XCTAssertTrue(app.buttons["game-controls"].exists)
        XCTAssertTrue(app.buttons["game-exit"].exists)
        XCTAssertEqual(app.buttons["game-settings"].frame.midY, menuY, accuracy: 2)
        viewport.coordinate(withNormalizedOffset: centre).tap()
        XCTAssertTrue(stick.waitForExistence(timeout: 3))
        // Verify pause remains available after the idle timeout. Landscape
        // and portrait game layout are exercised in the separate arcade
        // rotation test; rotating while an idle overlay is disappearing is
        // intermittently deferred by the iOS 27 simulator.
        viewport.coordinate(withNormalizedOffset: centre).tap()
        app.buttons["game-settings"].tap()
        XCTAssertTrue(app.buttons["settings-resume"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Save state"].exists)
        XCTAssertTrue(app.buttons["Load state"].exists)
        XCTAssertFalse(app.switches["Touch controls"].exists)
    }

    func testArcadeLayoutSwitchInBothOrientations() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview", "--paused-game", "--ui-layout-check"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        let fighter = app.buttons["game-sf2"]
        XCTAssertTrue(fighter.waitForExistence(timeout: 20))
        fighter.tap()
        app.buttons["play-selected"].tap()
        app.buttons["settings-resume"].tap()
        let layout = app.descendants(matching: .any).matching(identifier: "arcade-layout").firstMatch
        app.buttons["game-controls"].tap()
        XCTAssertTrue(layout.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Save state"].exists)
        XCTAssertFalse(app.buttons["Load state"].exists)
        layout.tap()
        XCTAssertTrue(app.buttons["Automatic (6 buttons)"].exists)
        app.buttons["3 buttons"].tap()
        app.buttons["controls-done"].tap()
        let third = app.descendants(matching: .any).matching(identifier: "pad-3").firstMatch
        let sixth = app.descendants(matching: .any).matching(identifier: "pad-6").firstMatch
        XCTAssertTrue(third.waitForExistence(timeout: 5))
        // Choosing a layout reveals the touch controls even with a connected controller.
        let stick = app.descendants(matching: .any).matching(identifier: "pad-stick").firstMatch
        XCTAssertTrue(stick.waitForExistence(timeout: 5))
        XCTAssertEqual(stick.label, "Directional joystick")
        XCTAssertFalse(sixth.exists)
        verifyToolbar(in: app)
        XCUIDevice.shared.orientation = .portrait
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        // A native tap synchronises with the rotation animation. Verify it
        // actually opens the menu and changes the visible gameplay buttons.
        app.buttons["game-controls"].tap()
        layout.tap()
        let automatic = app.buttons["Automatic (6 buttons)"]
        XCTAssertTrue(automatic.waitForExistence(timeout: 5))
        automatic.tap()
        app.buttons["controls-done"].tap()
        XCTAssertTrue(sixth.waitForExistence(timeout: 5))
        verifyToolbar(in: app)
        attach("Arcade-six-buttons-portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        // The new landscape controls are laid out after the orientation setter returns.
        let landscapeControls = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height && sixth.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [landscapeControls], timeout: 5), .completed)
        let video = app.descendants(matching: .any).matching(identifier: "game-viewport").firstMatch
        XCTAssertEqual(video.frame.width, app.frame.width, accuracy: 2)
        XCTAssertEqual(video.frame.height, app.frame.height, accuracy: 2)
        verifyToolbar(in: app)
        attach("Arcade-six-buttons-landscape")
    }

    private func verifyPortraitInsets(_ app: XCUIApplication, _ video: XCUIElement) {
        // Tall portrait iPhones have a sensor housing or Dynamic Island.
        let tallPhone = app.frame.height / app.frame.width > 2
        XCTAssertGreaterThanOrEqual(video.frame.minY - app.frame.minY, tallPhone ? 44 : 4)
        XCTAssertLessThan(video.frame.minY - app.frame.minY, 100)
    }

    private func verifyToolbar(in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let coin = app.buttons["COIN"]
        let start = app.buttons["START"]
        let controls = app.buttons["game-controls"]
        let settings = app.buttons["game-settings"]
        let exit = app.buttons["game-exit"]
        XCTAssertTrue(coin.isHittable && start.isHittable)
        XCTAssertTrue(controls.isHittable && settings.isHittable && exit.isHittable)
        XCTAssertEqual(controls.label, "Controls")
        XCTAssertEqual(settings.label, "Settings")
        XCTAssertEqual(exit.label, "Exit")
        // Coin/Start stay left; the same labelled commands stay right in both orientations.
        XCTAssertEqual(coin.frame.midY, start.frame.midY, accuracy: 5)
        XCTAssertLessThan(coin.frame.midX, start.frame.midX)
        XCTAssertLessThan(start.frame.maxX, controls.frame.minX + 1)
        XCTAssertLessThan(controls.frame.midX, settings.frame.midX)
        XCTAssertLessThan(settings.frame.midX, exit.frame.midX)
        XCTAssertEqual(controls.frame.midY, settings.frame.midY, accuracy: 5)
        XCTAssertEqual(exit.frame.midY, settings.frame.midY, accuracy: 5)
        XCTAssertGreaterThan(settings.frame.midX, app.frame.midX)
        if app.frame.height > app.frame.width {
            let video = app.descendants(matching: .any).matching(identifier: "game-viewport").firstMatch
            verifyPortraitInsets(app, video)
            XCTAssertGreaterThanOrEqual(coin.frame.minY, video.frame.maxY - 2)
        }
    }

    func testContinuousMovementAppliesImmediatelyInBothOrientations() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview", "--paused-game", "--ui-layout-check"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let fighter = app.buttons["game-sf2"]
        XCTAssertTrue(fighter.waitForExistence(timeout: 20))
        fighter.tap()
        app.buttons["play-selected"].tap()
        app.buttons["settings-resume"].tap()
        app.buttons["game-controls"].tap()
        let layout = app.descendants(matching: .any).matching(identifier: "joypad-type").firstMatch
        XCTAssertTrue(layout.waitForExistence(timeout: 5))
        layout.tap()
        let continuous = app.buttons["Continuous finger movement"]
        XCTAssertTrue(continuous.waitForExistence(timeout: 5))
        continuous.tap()
        app.buttons["controls-done"].tap()
        let stick = app.descendants(matching: .any).matching(identifier: "pad-stick").firstMatch
        XCTAssertTrue(stick.waitForExistence(timeout: 5))
        XCTAssertEqual(stick.label, "Continuous finger movement")
        XCTAssertGreaterThan(stick.frame.width, 125)
        // Rotate without reopening the menu: the selected type must carry through.
        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height && stick.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 5), .completed)
        XCTAssertEqual(stick.label, "Continuous finger movement")
        verifyToolbar(in: app)
        app.buttons["game-controls"].tap()
        layout.tap()
        app.buttons["Joystick"].tap()
        app.buttons["controls-done"].tap()
        XCTAssertTrue(stick.waitForExistence(timeout: 5))
        XCTAssertEqual(stick.label, "Directional joystick")
        verifyToolbar(in: app)
        attach("Landscape-new-controls")
    }

    func testPortraitActionSideAndRaisedDPad() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview", "--paused-game", "--ui-layout-check"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let fighter = app.buttons["game-sf2"]
        XCTAssertTrue(fighter.waitForExistence(timeout: 20))
        fighter.tap()
        app.buttons["play-selected"].tap()
        app.buttons["settings-resume"].tap()
        app.buttons["game-controls"].tap()
        let type = app.descendants(matching: .any).matching(identifier: "joypad-type").firstMatch
        XCTAssertTrue(type.waitForExistence(timeout: 10))
        type.tap()
        app.buttons["D-pad"].tap()
        let actions = app.switches["actions-left"].firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        if (actions.value as? String) != "1" { actions.tap() }
        let raised = app.switches["Raise controls"].firstMatch
        if (raised.value as? String) != "1" { raised.tap() }
        app.buttons["controls-done"].tap()
        let stick = app.descendants(matching: .any).matching(identifier: "pad-stick").firstMatch
        let action = app.descendants(matching: .any).matching(identifier: "pad-3").firstMatch
        XCTAssertTrue(stick.waitForExistence(timeout: 10))
        XCTAssertEqual(stick.label, "D-pad")
        XCTAssertLessThan(action.frame.maxX, stick.frame.minX)
        XCTAssertGreaterThanOrEqual(action.frame.width, 44)
        XCTAssertLessThanOrEqual(stick.frame.maxY, app.frame.maxY - 44)
        let video = app.descendants(matching: .any).matching(identifier: "game-viewport").firstMatch
        verifyPortraitInsets(app, video)
        attach("Portrait-left-handed-D-pad")
    }

    func testConsoleSetupReturnsToTheGame() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview", "--paused-game"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        let game = app.buttons["game-Super Mario World (USA)"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        game.tap()
        app.buttons["play-selected"].tap()
        app.buttons["settings-resume"].tap()
        app.buttons["game-settings"].tap()
        let setup = app.buttons["emulator-setup"]
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        setup.tap()
        XCTAssertTrue(app.staticTexts["Super Nintendo setup"].waitForExistence(timeout: 5))
        app.buttons["setup-done"].tap()
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        app.buttons["settings-resume"].tap()
        XCTAssertTrue(app.buttons["game-settings"].waitForExistence(timeout: 5))
    }

    func testExitIsSeparateAndCanBeCancelledInBothOrientations() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview", "--paused-game", "--ui-layout-check"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        let play = app.buttons["play-selected"]
        XCTAssertTrue(play.waitForExistence(timeout: 20))
        play.tap()
        app.buttons["settings-resume"].tap()
        let exit = app.buttons["game-exit"]
        XCTAssertTrue(exit.waitForExistence(timeout: 5))
        exit.tap()
        XCTAssertTrue(app.staticTexts["Return to library?"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save state"].exists)
        XCTAssertFalse(app.buttons["Load state"].exists)
        XCTAssertTrue(app.buttons["exit-confirm"].isHittable)
        app.buttons["exit-cancel"].tap()
        XCTAssertTrue(exit.waitForExistence(timeout: 5))

        XCUIDevice.shared.orientation = .portrait
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.height > app.frame.width && exit.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 5), .completed)
        exit.tap()
        XCTAssertTrue(app.staticTexts["Return to library?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["exit-cancel"].isHittable)
        attach("Exit-confirmation-portrait")
        app.buttons["exit-confirm"].tap()
        XCTAssertTrue(play.waitForExistence(timeout: 5))
    }

    func testLibraryFolderEntryAndSettingsInBothOrientations() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        XCTAssertTrue(app.buttons["add-folder"].waitForExistence(timeout: 20))
        app.buttons["game-sf2"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "selected-title", "Street Fighter II")).firstMatch.waitForExistence(timeout: 5))
        attach("Library-landscape")
        app.buttons["add-folder"].tap()
        XCTAssertTrue(app.buttons["choose-folder"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Includes subfolders and keeps the ROMs in their original location. Select the folder in Files, then tap Open."].exists)
        attach("Add-folder")
        app.buttons["Done"].tap()
        app.buttons["open-settings"].tap()
        XCTAssertTrue(app.buttons["settings-Folder setup"].waitForExistence(timeout: 5))
        attach("Settings-landscape")
        app.buttons["save-exit"].tap()
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["add-folder"].waitForExistence(timeout: 5))
        attach("Library-portrait")
        app.buttons["add-folder"].tap()
        XCTAssertTrue(app.buttons["choose-folder"].waitForExistence(timeout: 5))
    }
    func testOpenProfilesFromLibraryAndSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let player = app.buttons["Player 1"]
        XCTAssertTrue(player.waitForExistence(timeout: 20))
        player.tap()
        XCTAssertTrue(app.navigationBars["Profiles"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add player"].exists)
        app.buttons["Done"].tap()

        app.buttons["open-settings"].tap()
        app.buttons["settings-Profiles"].tap()
        XCTAssertTrue(app.navigationBars["Profiles"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Player 1"].exists)
        let newName = app.textFields["profile-new-name"]
        XCTAssertTrue(newName.waitForExistence(timeout: 10))
        XCTAssertTrue(newName.isHittable)
        newName.tap()
        // A cold simulator can take several seconds to launch the keyboard
        // service. A hardware keyboard can leave the on-screen keys hidden.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 8) {
            newName.tap()
        }
        newName.typeText("Guest")
        XCTAssertEqual(newName.value as? String, "Guest")
        app.buttons["profile-add"].tap()
        XCTAssertTrue(app.buttons["Guest"].waitForExistence(timeout: 5))
        app.buttons["Player 1"].tap()
        XCTAssertTrue(app.buttons["Player 1"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["save-exit"].waitForExistence(timeout: 5))
    }

    func testAppearanceAndScreensaverPreviews() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        XCTAssertTrue(app.buttons["settings-Appearance"].waitForExistence(timeout: 8))
        app.buttons["settings-Appearance"].tap()
        let swatch = app.buttons["Light blue"]
        let preview = app.descendants(matching: .any).matching(identifier: "appearance-preview").firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertLessThan(swatch.frame.maxX, preview.frame.minX)
        swatch.tap()
        XCTAssertTrue((preview.value as? String)?.contains("Light blue") == true)
        attach("Appearance-landscape")
        XCUIDevice.shared.orientation = .portrait
        // Rotation rebuilds the adaptive preview's accessibility element.
        // Wait for orientation first, then resolve fresh elements. Snapshot
        // queries on this runner can each take several seconds; do not put
        // multiple queries inside a five-second polling predicate.
        let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.height > app.frame.width
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 15), .completed)
        let portraitPreview = app.descendants(matching: .any)
            .matching(identifier: "appearance-preview").firstMatch
        let portraitSwatch = app.buttons["Light blue"]
        XCTAssertTrue(portraitPreview.waitForExistence(timeout: 15))
        XCTAssertTrue(portraitSwatch.waitForExistence(timeout: 10))
        XCTAssertTrue(portraitSwatch.isHittable)
        XCTAssertLessThan(portraitSwatch.frame.maxX, portraitPreview.frame.minX)
        XCTAssertTrue((portraitPreview.value as? String)?.contains("Light blue") == true)
        attach("Appearance-portrait")
        XCTAssertFalse(app.buttons["Preview screensaver"].exists)
        app.buttons["appearance-save"].tap()
        app.buttons["settings-Screensaver"].tap()
        let show = app.buttons["Preview screensaver"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.tap()
        let wake = app.buttons["dismiss-screensaver"]
        XCTAssertTrue(wake.waitForExistence(timeout: 5))
        XCTAssertEqual(wake.frame.midX, app.frame.midX, accuracy: 4)
        XCTAssertGreaterThan(wake.frame.midY, app.frame.maxY - 95)
        let logo = app.descendants(matching: .any).matching(identifier: "screensaver-logo").firstMatch
        XCTAssertTrue(logo.waitForExistence(timeout: 5))
        let start = logo.frame.origin
        let moving = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            abs(logo.frame.minX - start.x) + abs(logo.frame.minY - start.y) > 8
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [moving], timeout: 6), .completed)
        attach("Screensaver-preview")
        wake.tap()
        XCTAssertTrue(show.waitForExistence(timeout: 5))
    }

    func testReorderSystemsInBrowsingSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        app.buttons["settings-Customise browsing"].tap()
        let mame = app.cells.containing(.switch, identifier: "MAME / Arcade").firstMatch
        let fbneo = app.cells.containing(.switch, identifier: "FinalBurn Neo").firstMatch
        XCTAssertTrue(mame.waitForExistence(timeout: 5))
        XCTAssertTrue(fbneo.exists)
        // The explicit arrows work even if iOS hides its drag handles.
        let moveUp = app.buttons["move-system-up-fbneo"]
        XCTAssertTrue(moveUp.waitForExistence(timeout: 5))
        moveUp.tap()
        XCTAssertLessThan(fbneo.frame.midY, mame.frame.midY)
        attach("System-order")
        app.buttons["browsing-save"].tap()
        app.buttons["save-exit"].tap()
        let first = app.buttons["nav-FinalBurn Neo"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertLessThan(first.frame.midX, app.buttons["nav-MAME / Arcade"].frame.midX)
    }

    func testPortraitSystemStripAndOptionalCategories() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let mame = app.buttons.matching(identifier: "nav-MAME / Arcade")
        XCTAssertTrue(mame.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(mame.count, 1, "Portrait must not have two system selectors")
        XCTAssertFalse(app.buttons["Category"].exists)
        app.buttons["open-settings"].tap()
        app.buttons["settings-Customise browsing"].tap()
        let categories = app.buttons["categories-column-toggle"]
        XCTAssertTrue(categories.waitForExistence(timeout: 5))
        XCTAssertEqual(categories.label, "Hide categories")
        categories.tap()
        let switched = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            categories.label == "Show categories"
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [switched], timeout: 6), .completed)
        app.buttons["browsing-save"].tap()
        app.buttons["save-exit"].tap()

        // Verify actual landscape column rendering in a fresh landscape
        // session; iOS 27 may defer rotation after closing Settings.
        app.terminate()
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["--ui-preview", "--ui-preview-hide-categories"]
        app.launch()
        XCTAssertTrue(app.buttons["open-settings"].waitForExistence(timeout: 20))
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 15), .completed)
        XCTAssertFalse(app.buttons["nav-All ROMs"].exists, "The categories column must be hidden")
        XCTAssertTrue(app.textFields["Search ROMs"].exists)
        attach("Categories-hidden-landscape")
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
