import XCTest

/// Turning an iPad (like folding an iPhone Duo) switches the album page and the full player between their column and side by side
/// layouts while the app runs: the pushed page, the open player and playback must all survive it. Needs a server
/// (`TEST_RUNNER_SW_SERVER/USER/PASS`, e.g. https://demo.spinwell.app reviewer) and an album id on it (`TEST_RUNNER_SW_ALBUM`);
/// skips without them, and on a phone, which stays in portrait. `TEST_RUNNER_SW_OUT=/dir` keeps a screenshot of each step.
final class Turn: XCTestCase {
    let env = ProcessInfo.processInfo.environment
    let app = XCUIApplication()

    func shot(_ name: String) {
        guard let out = env["SW_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/turn-\(name).png"))
    }

    func testTurningKeepsPagePlayerAndPlayback() throws {
        guard let s = env["SW_SERVER"], let u = env["SW_USER"], let p = env["SW_PASS"], let album = env["SW_ALBUM"] else { throw XCTSkip("no SW_SERVER/USER/PASS/ALBUM") }
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("a phone stays in portrait") }
        continueAfterFailure = false
        skipAnimationIdleWait() // added first so it is restored last, after the orientation teardown (which also waits for idle)
        XCUIDevice.shared.orientation = .portrait
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait } // a failure in landscape must not leave the next test sideways
        app.launchArguments = ["-server", s, "-user", u, "-pass", p, "-open", "album:\(album)", "-playalbum", album, "-startat", "1", "-player", "1"]
        app.launch()
        let albumPlay = app.buttons["play"].firstMatch
        let mini = app.descendants(matching: .any)["mini-player"].firstMatch
        XCTAssertTrue(albumPlay.waitForExistence(timeout: 30), "the album page did not open")
        XCTAssertTrue(mini.waitForExistence(timeout: 30), "nothing plays")
        let close = app.buttons["player-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "the full player did not open")
        let pause = app.buttons["player-play"]
        XCTAssertTrue(pause.waitForLabel("Pause", timeout: 20), "playback did not start")
        shot("1-player-portrait")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        XCTAssertTrue(close.exists, "turning closed the full player")
        XCTAssertEqual(pause.label, "Pause", "turning stopped playback")
        shot("2-player-landscape")
        let cover = app.descendants(matching: .any)["player-cover"].firstMatch
        XCTAssertLessThan(cover.frame.maxX, pause.frame.minX, "landscape: the cover sits beside the controls")

        close.tap()
        XCTAssertTrue(albumPlay.waitForExistence(timeout: 10), "the album page was dropped")
        shot("3-album-landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        XCTAssertTrue(albumPlay.exists, "turning back dropped the album page")
        XCTAssertTrue(mini.exists, "turning back dropped the mini player")
        shot("4-album-portrait")
    }

    /// A hardware keyboard: space plays and pauses in the full player, and types a space in the search field.
    func testSpaceKey() throws {
        guard let s = env["SW_SERVER"], let u = env["SW_USER"], let p = env["SW_PASS"], let album = env["SW_ALBUM"] else { throw XCTSkip("no SW_SERVER/USER/PASS/ALBUM") }
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("a hardware keyboard is an iPad thing") }
        continueAfterFailure = false
        skipAnimationIdleWait()
        app.launchArguments = ["-server", s, "-user", u, "-pass", p, "-playalbum", album, "-startat", "1", "-player", "1"]
        app.launch()
        let close = app.buttons["player-close"], pause = app.buttons["player-play"]
        XCTAssertTrue(close.waitForExistence(timeout: 30), "the full player did not open")
        XCTAssertTrue(pause.waitForLabel("Pause", timeout: 20), "playback did not start")
        sleep(2) // presses a person could make
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(pause.waitForLabel("Play", timeout: 5), "space did not pause")
        sleep(2)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(pause.waitForLabel("Pause", timeout: 5), "space did not play")
        close.tap()
        app.buttons["Search"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no search field")
        field.tap()
        field.typeKey("a", modifierFlags: []); field.typeKey(" ", modifierFlags: []); field.typeKey("b", modifierFlags: [])
        // a key command that handled the space would have kept it from the field, so this also shows playback was left alone
        XCTAssertEqual((field.value as? String)?.lowercased(), "a b", "space in the search field did not type a space") // the field capitalizes
    }
}

extension XCTestCase {
    /// UIKit sometimes reports the start of one of its own animations and never the stop (iPadOS 27.2: a rotation animation
    /// after a turn, and something while typing in the search field). XCTest counts UIView animation starts and stops to tell
    /// when the app is idle, so it then sees the app as busy and waits 60 s before every action ("App animations complete
    /// notification not received"), though nothing is animating (#1160).
    /// This skips only that animation check, for the rest of the test and the teardown blocks added after this call; XCTest
    /// still waits for the app's main run loop to go idle.
    /// Uses a private XCUIAutomation method and does nothing if a later Xcode drops it.
    func skipAnimationIdleWait() {
        guard let c = NSClassFromString("XCUIApplicationProcess"),
              let m = class_getInstanceMethod(c, NSSelectorFromString("_supportsAnimationsIdleNotifications")) else { return }
        let no: @convention(block) (AnyObject) -> Bool = { _ in false }
        let old = method_setImplementation(m, imp_implementationWithBlock(no))
        addTeardownBlock { method_setImplementation(m, old) }
    }
}

extension XCUIElement {
    func waitForLabel(_ label: String, timeout: TimeInterval) -> Bool {
        let e = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: self)
        return XCTWaiter().wait(for: [e], timeout: timeout) == .completed
    }
}
