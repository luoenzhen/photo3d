import XCTest

final class AppTests: XCTestCase {
    let app = XCUIApplication()

    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testSampleViewer() {
        app.launch()
        shot("1-start")
        app.buttons["Try the 3D viewer with a sample"].tap()
        XCTAssertTrue(app.buttons["Reset view"].waitForExistence(timeout: 10))
        sleep(2)
        shot("2-mug")
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.45))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.55))
        from.press(forDuration: 0.05, thenDragTo: to)
        sleep(2)
        shot("3-mug-rotated")
        app.buttons["Reset view"].tap()
        sleep(2)
        shot("4-mug-reset")
    }

    func testUSDZFile() {
        app.launchEnvironment["PHOTO3D_FILE"] = "/tmp/test.usdz"
        app.launch()
        XCTAssertTrue(app.buttons["Reset view"].waitForExistence(timeout: 10))
        sleep(3)
        shot("5-usdz")
    }

    func testChoosePhoto() {
        app.launch()
        app.buttons["Choose photo"].tap()
        sleep(6)
        shot("6-picker")
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let make = app.buttons["Make 3D model"]
        XCTAssertTrue(make.waitForExistence(timeout: 20))
        shot("7-photo-chosen")
        make.tap()
        sleep(1)
        shot("8-no-key-message")
        XCTAssertTrue(app.staticTexts["Add your Meshy API key in Settings first."].exists)
    }
}
