import Foundation
import Testing

@testable import SwiftGantt

@Test func nestedFoldsRespectSiblingBoundaries() {
  let date = Date(timeIntervalSince1970: 0)
  let group = GanttRow.Kind.group(date...date)
  let rows = [
    GanttRow(id: "a", name: "A", kind: group),
    GanttRow(id: "b", name: "B", kind: group, depth: 1),
    GanttRow(id: "c", name: "C", kind: .task(nil), depth: 2),
    GanttRow(id: "d", name: "D", kind: .task(nil), depth: 1),
    GanttRow(id: "e", name: "E", kind: .milestone(date)),
  ]
  #expect(rows.visibleRows(folded: ["a", "b"]).map(\.id) == ["a", "e"])
  #expect(rows.visibleRows(folded: ["b"]).map(\.id) == ["a", "b", "d", "e"])
  #expect(rows.visibleRows(folded: []) == rows)
}

@Test func milestoneAndUnscheduledRanges() {
  let date = Date(timeIntervalSince1970: 0)
  #expect(GanttRow(id: "1", name: "Ship", kind: .milestone(date)).range == date...date)
  #expect(GanttRow(id: "2", name: "Later", kind: .task(nil)).range == nil)
}

@Test func invalidRowValuesAreNormalized() {
  let row = GanttRow(
    id: "1", name: "Task", kind: .task(nil), depth: -1,
    completion: .nan, predecessor: "1")
  #expect(row.depth == 0)
  #expect(row.completion == 0)
  #expect(row.predecessor == nil)
  #expect(GanttRow(id: "2", name: "Done", kind: .task(nil), completion: 2).completion == 1)
}

@Test func resizeStopsAtOneDay() {
  let start = Date(timeIntervalSince1970: 0)
  let end = Date(timeIntervalSince1970: 86400)
  let row = GanttRow(id: "1", name: "Build", kind: .task(start...end))
  let calendar = Calendar(identifier: .gregorian)
  #expect(row.editedRange(.start, days: 7, calendar: calendar) == end...end)
  #expect(row.editedRange(.end, days: -7, calendar: calendar) == start...start)
}

@Test func movingAcrossDaylightSavingPreservesLocalDates() throws {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
  func midnight(_ day: Int) throws -> Date {
    try #require(calendar.date(from: DateComponents(year: 2025, month: 3, day: day)))
  }
  let original = try midnight(8)...midnight(9)
  let expected = try midnight(9)...midnight(10)
  let row = GanttRow(id: "1", name: "Build", kind: .task(original))
  #expect(row.editedRange(.move, days: 1, calendar: calendar) == expected)
}

@Test func onlyScheduledTasksCanMove() {
  let date = Date(timeIntervalSince1970: 0)
  for kind in [GanttRow.Kind.task(nil), .milestone(date), .group(date...date)] {
    let row = GanttRow(id: "1", name: "Plan", kind: kind)
    #expect(row.editedRange(.move, days: 1, calendar: .current) == row.range)
  }
}

@Test func dependencyBypassesInterveningBars() {
  let a = CGRect(x: 10, y: 10, width: 50, height: 30)
  let b = CGRect(x: 60, y: 160, width: 50, height: 30)
  let bars = [
    CGRect(x: 80, y: 110, width: 50, height: 30),
    CGRect(x: 40, y: 60, width: 50, height: 30),
  ]
  for (from, to, boundary) in [(a, b, 150.0), (b, a, 50.0)] {
    let path = DependencyRoute(source: from, target: to, obstacles: bars, entryY: boundary).points
    #expect(path.first == CGPoint(x: from.maxX, y: from.midY))
    #expect(path.last == CGPoint(x: to.minX, y: to.midY))
    for (start, end) in zip(path, path.dropFirst()) {
      let segment = CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y)
        .standardized.insetBy(dx: -1, dy: -1)
      #expect(!bars.contains { $0.intersects(segment) })
    }
  }
}
