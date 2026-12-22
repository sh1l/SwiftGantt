import XCTest

final class GanttDemoUITests: XCTestCase {
  @MainActor func testEditSchedule() throws {
    let app = XCUIApplication()
    app.launch()
    let bar = app.buttons["ganttBar-Research"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10))
    let initial = bar.frame
    let center = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    center.press(
      forDuration: 0.65, thenDragTo: center.withOffset(CGVector(dx: initial.width, dy: 0)),
      withVelocity: 120, thenHoldForDuration: 0.25)
    XCTAssertGreaterThan(bar.frame.minX, initial.minX)
    XCTAssertEqual(bar.frame.width, initial.width, accuracy: 2)

    let edge = bar.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
      .withOffset(CGVector(dx: 8, dy: 0))
    edge.press(
      forDuration: 0.08, thenDragTo: edge.withOffset(CGVector(dx: initial.width / 2, dy: 0)),
      withVelocity: 100, thenHoldForDuration: 0.2)
    XCTAssertGreaterThan(bar.frame.width, initial.width)

    let extended = bar.frame
    let leading = bar.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
      .withOffset(CGVector(dx: -8, dy: 0))
    leading.press(
      forDuration: 0.08, thenDragTo: leading.withOffset(CGVector(dx: initial.width / 2, dy: 0)),
      withVelocity: 90, thenHoldForDuration: 0.2)
    XCTAssertLessThan(bar.frame.width, extended.width)
    XCTAssertEqual(bar.frame.maxX, extended.maxX, accuracy: 2)

    XCTAssertFalse(app.textFields.firstMatch.exists)
  }

  @MainActor func testCreateTask() {
    let app = XCUIApplication()
    app.launch()
    let bar = app.buttons["ganttBar-Research"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10))
    let initial = bar.frame
    // Hold the empty calendar cell to the right of the first task.
    app.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: initial.maxX + initial.width, dy: initial.midY))
      .press(forDuration: 0.6)
    let field = app.textFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    XCTAssertNotEqual(field.value as? String, "Research")
    field.tap()
    field.typeText("Demo")
    app.buttons["Зберегти"].tap()
    XCTAssertTrue(app.buttons["ganttBar-Demo"].waitForExistence(timeout: 5))
  }

  @MainActor func testCollapseAndExpand() {
    let app = XCUIApplication()
    app.launch()
    let task = app.buttons["ganttBar-Research"]
    XCTAssertTrue(task.waitForExistence(timeout: 10))
    app.buttons["Collapse group"].firstMatch.tap()
    let hidden = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: task)
    wait(for: [hidden], timeout: 5)
    XCTAssertTrue(app.buttons["ganttBar-Development"].exists)
    app.buttons["Expand group"].firstMatch.tap()
    XCTAssertTrue(task.waitForExistence(timeout: 4))
  }
}

extension GanttDemoUITests {
  @MainActor func testReorderFromNameColumn() {
    let app = XCUIApplication()
    app.launch()
    let research = app.buttons["ganttName-Research"]
    let wireframes = app.buttons["ganttName-Wireframes"]
    let bar = app.buttons["ganttBar-Research"]
    guard research.waitForExistence(timeout: 10) else {
      XCTFail("Missing task name")
      return
    }
    let original = bar.frame
    let handle = CGVector(dx: 0.28, dy: 0.5)
    research.coordinate(withNormalizedOffset: handle).press(
      forDuration: 0.6,
      thenDragTo: wireframes.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.8)),
      withVelocity: 170, thenHoldForDuration: 0.2)
    XCTAssertGreaterThan(research.frame.midY, wireframes.frame.midY)
    XCTAssertEqual(bar.frame.midY, research.frame.midY, accuracy: 2)
    XCTAssertEqual(bar.frame.minX, original.minX, accuracy: 2)
    XCTAssertEqual(bar.frame.width, original.width, accuracy: 2)
    XCTAssertFalse(app.textFields.firstMatch.exists)

    let api = app.buttons["ganttName-API"]
    research.coordinate(withNormalizedOffset: handle).press(
      forDuration: 0.6,
      thenDragTo: api.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.8)),
      withVelocity: 220, thenHoldForDuration: 0.2)
    XCTAssertGreaterThan(research.frame.midY, api.frame.midY)
    XCTAssertLessThan(research.frame.midY, app.buttons["ganttName-Sign in"].frame.midY)
    XCTAssertEqual(bar.frame.minX, original.minX, accuracy: 2)
    research.tap()
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
    XCTAssertEqual(app.textFields.firstMatch.value as? String, "Research")
  }
}

extension GanttDemoUITests {
  @MainActor func testReorderScrollsToLaterTasks() {
    let app = XCUIApplication()
    app.launch()
    let name = app.buttons["ganttName-Research"]
    guard name.waitForExistence(timeout: 10) else {
      XCTFail("Missing task name")
      return
    }
    let start = name.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
    let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.9))
    start.press(forDuration: 0.6, thenDragTo: edge, withVelocity: 420, thenHoldForDuration: 1.1)
    let testing = app.buttons["ganttName-Unit tests"]
    XCTAssertTrue(testing.waitForExistence(timeout: 4))
    XCTAssertGreaterThan(name.frame.midY, testing.frame.midY)
    XCTAssertTrue(name.isHittable)
  }
}
