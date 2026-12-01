import XCTest

final class KeyboardUITests: XCTestCase {
    @MainActor func testRewriteDuringComposition() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("This practice-response test requires a disposable simulator.")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["--prototype"]
        app.launch()
        let editor = app.textViews["draft"]
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        let space = app.buttons["pinyin.space"].firstMatch
        XCTAssertTrue(space.waitForExistence(timeout: 6), app.debugDescription)
        for c in "jianmain" {
            let key = app.buttons[String(c)].firstMatch
            XCTAssertTrue(key.exists, app.debugDescription)
            key.tap()
        }
        XCTAssertTrue(app.buttons["捡main"].firstMatch.waitForExistence(timeout: 3), app.debugDescription)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Prototype-candidates"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let rewrite = app.buttons["敬語"].firstMatch
        XCTAssertTrue(rewrite.exists, app.debugDescription)
        rewrite.tap()
        let predicate = NSPredicate(format: "value == %@", "我们明天捡main，行吗？")
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: editor)], timeout: 5)
        XCTAssertEqual(result, .completed, app.debugDescription)
        let replace = app.staticTexts["ご確認のほど、よろしくお願いいたします。"].firstMatch
        XCTAssertTrue(replace.waitForExistence(timeout: 8), app.debugDescription)
        replace.tap()
        let replaced = NSPredicate(format: "value == %@", "ご確認のほど、よろしくお願いいたします。")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: replaced, object: editor)], timeout: 8), .completed, app.debugDescription)
        #endif
    }

    @MainActor func testContainerOptInAndSwitchBack() throws {
        let container = XCUIApplication(bundleIdentifier: "com.core7.keigobutton")
        container.launchArguments = ["-aikJP.hasCompletedFirstRun", "NO", "-aikJP.onboardingVersion", "interactive_v3",
                                     "-aikJP.interactiveOnboardingStarted", "YES", "-aikJP.interactiveOnboardingPageIndex", "0"]
        let host = XCUIApplication()
        for chinese in [false, true] {
            container.launch()
            let option = container.buttons[chinese ? "简体中文 · 拼音" : "日本語"].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 8), container.debugDescription)
            option.tap()
            host.launch()
            let space = host.buttons["pinyin.space"].firstMatch
            if chinese {
                XCTAssertTrue(space.waitForExistence(timeout: 8), host.debugDescription)
                for c in "womem" { host.buttons[String(c)].firstMatch.tap() }
                XCTAssertTrue(host.buttons["我们"].firstMatch.waitForExistence(timeout: 4))
                host.buttons["pinyin.space"].firstMatch.tap()
                XCTAssertEqual(host.textViews["draft"].value as? String, "我们")
            } else {
                let k = host.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", "k")).firstMatch
                XCTAssertTrue(k.waitForExistence(timeout: 8), host.debugDescription)
                XCTAssertFalse(space.exists)
                k.tap()
                host.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", "a")).firstMatch.tap()
                XCTAssertEqual(host.textViews["draft"].value as? String, "か")
            }
            host.terminate()
            container.terminate()
        }
    }

    @MainActor func testNativeSpaceAndBackspace() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--apple"]
        app.launch()
        let editor = app.textViews["draft"]
        editor.tap()
        let keyboard = app.keyboards.firstMatch
        for letter in "womem" { keyboard.keys[String(letter)].tap() }
        keyboard.keys["delete"].tap()
        keyboard.keys["n"].tap()
        keyboard.keys["space"].tap()
        XCTAssertEqual(editor.value as? String, "我们")
    }
}
