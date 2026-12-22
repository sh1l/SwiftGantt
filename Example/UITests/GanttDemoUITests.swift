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
