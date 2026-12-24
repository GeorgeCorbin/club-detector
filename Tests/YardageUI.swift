import XCTest

final class YardageUI: XCTestCase {
  @MainActor func testCourseAndTarget() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launch()
    let search = app.textFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 15))
    func capture(_ title: String) {
      let shot = XCTAttachment(screenshot: app.screenshot())
      shot.name = title
      shot.lifetime = .keepAlways
      add(shot)
    }
    capture("Home")
    search.tap()
    search.typeText("East Lake")
    let east = app.buttons["w25587469"]
    XCTAssertTrue(east.waitForExistence(timeout: 10))
    capture("Search")
    east.tap()
    XCTAssertTrue(app.buttons["Expand map"].waitForExistence(timeout: 5))
    let tracking = app.buttons["shot-tracking"]
    XCTAssertTrue(tracking.waitForExistence(timeout: 4))
    if !tracking.isHittable { app.swipeUp() }
    tracking.tap()
    XCTAssertTrue(app.staticTexts["Register a sensor in My bag first."].waitForExistence(timeout: 4))
    app.buttons["Done"].tap()
    let point = app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.32))
    point.tap()
    let clear = app.buttons["Clear target"]
    XCTAssertTrue(clear.waitForExistence(timeout: 3))
    let first = app.descendants(matching: .any)["From tee"].firstMatch
    let old = first.label
    let second = app.descendants(matching: .any)["To center"].firstMatch
    let before = second.label
    point.press(
      forDuration: 0.12,
      thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.70, dy: 0.30)))
    XCTAssertNotEqual(old, first.label)
    XCTAssertNotEqual(before, second.label)
    app.buttons["Expand map"].tap()
    XCTAssertTrue(app.buttons["Close map"].waitForExistence(timeout: 4))
    XCTAssertTrue(clear.exists)
    app.buttons["Set pin"].tap()
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.17)).tap()
    app.buttons["Done"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["To pin"].firstMatch.exists)
    app.buttons["Close map"].tap()
    clear.tap()
    XCTAssertFalse(clear.exists)
    app.buttons["Next hole"].tap()
    app.buttons.matching(NSPredicate(format: "label CONTAINS 'East Lake'")).firstMatch.tap()
    XCTAssertTrue(search.waitForExistence(timeout: 4))
    app.buttons["w34772857"].tap()
    XCTAssertTrue(app.buttons["Expand map"].waitForExistence(timeout: 5))
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.32)).tap()
    XCTAssertTrue(clear.waitForExistence(timeout: 3))
    capture("Target")
    app.buttons["Expand map"].tap()
    XCTAssertTrue(app.buttons["Close map"].waitForExistence(timeout: 4))
    capture("Expanded")
  }
}
