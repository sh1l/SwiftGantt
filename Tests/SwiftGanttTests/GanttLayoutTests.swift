import Foundation
import Testing

@testable import SwiftGantt

@Test func visibleRangeIncludesBothEdgesUnderNavigation() {
  var view = GanttViewport()
  view.tableZoom = 0.65
  view.offset.y = 1500
  let rows = view.renderedRows(
    count: 100, height: 54, inset: 110, viewportHeight: 1200, foldingCount: 0)
  #expect(rows.contains(23))
  #expect(rows.contains(48))
  #expect(
    view.renderedRows(count: 5, height: 54, inset: 110, viewportHeight: 1200, foldingCount: 0)
      .isEmpty)
}

@Test func zoomKeepsAnchorAndHitTestsAligned() {
  var view = GanttViewport()
  let size = CGSize(width: 400, height: 600)
  let today = view.calendar.startOfDay(for: .now)
  let last = view.day(today, 30)
  view.fit(size, firstDate: today, lastDate: last, showNames: false)
  view.offset = CGPoint(x: 40, y: 100)
  let before = view.date(at: 200)
  let row = view.row(at: 300, height: 54)
  view.zoomTable(
    2, from: (view.tableZoom, view.offset), anchor: CGPoint(x: 0.5, y: 0.5),
    viewport: size, rowCount: 40, height: 54, lastDate: last)
  #expect(view.date(at: 100) == before)
  #expect(view.row(at: 150, height: 54) == row)
  #expect(view.row(at: 10, height: 54) == nil)
  #expect(view.row(at: view.centerY(7, height: 54), height: 54) == 7)
}

@Test func foldingRemovesOnlyLinksWithHiddenEndpoints() {
  let day = Date.now
  let rows = [
    GanttRow(id: "a", name: "Group", kind: .group(day...day)),
    GanttRow(id: "b", name: "Task", kind: .task(day...day), depth: 1),
    GanttRow(id: "c", name: "Task", kind: .task(day...day), predecessor: "b"),
    GanttRow(id: "d", name: "Task", kind: .task(day...day), predecessor: "c"),
  ]
  #expect(GanttLayout(rows, folded: []).links.count == 2)
  let layout = GanttLayout(rows, folded: ["a"])
  #expect(layout.links.count == 1)
  #expect(layout.links.first?.source == 1)
  #expect(layout.links.first?.target == 2)
}

@Test func taskDropUsesStableIDsAndRejectsStaleRows() {
  let rows = ["a", "b", "c"].map { GanttRow(id: $0, name: $0, kind: .task(nil)) }
  var view = GanttViewport()
  view.offset.y = 12
  var move = TaskReorder(source: 1, id: "b", y: view.centerY(1, height: 54))
  #expect(move.drop(in: rows, layout: view, height: 54) == nil)
  move.y = view.header + 2
  #expect(move.drop(in: rows, layout: view, height: 54)?.placement == .before("a"))
  move.y = 220
  #expect(move.drop(in: rows, layout: view, height: 54)?.placement == .after("c"))
  #expect(move.drop(in: [rows[0], rows[2]], layout: view, height: 54) == nil)
}

@Test func liftedRowKeepsGrabPointAndOpensExactlyOneSlot() {
  let layout = GanttViewport()
  let move = TaskReorder(source: 1, id: "task", y: 260, grabOffset: 10)
  #expect(move.top(in: layout, height: 54, available: 500) == 223)
  let down = TaskReorder.Drop(edge: 4, placement: .after("third"))
  #expect([0, 2, 3, 4].map { move.shiftedIndex($0, drop: down) } == [0, 1, 2, 4])
  let up = TaskReorder.Drop(edge: 0, placement: .before("first"))
  #expect([0, 2, 3].map { move.shiftedIndex($0, drop: up) } == [1, 2, 3])
  #expect(move.scrollSpeed(in: layout, available: 500) == 0)
  #expect(move.scrollSpeed(in: layout, available: 270) > 0)
}

@Test func dropAtScrollLimitsSkipsSummaryAndMilestone() {
  let date = Date.now
  let rows = [
    GanttRow(id: "phase", name: "Design", kind: .group(date...date)),
    GanttRow(id: "a", name: "Research", kind: .task(nil), depth: 1),
    GanttRow(id: "b", name: "Prototype", kind: .task(nil), depth: 1),
    GanttRow(id: "ship", name: "Release", kind: .milestone(date)),
  ]
  let down = TaskReorder(source: 1, id: "a", y: 400)
  let up = TaskReorder(source: 2, id: "b", y: 0)
  #expect(down.drop(in: rows, layout: GanttViewport(), height: 54)?.placement == .after("b"))
  #expect(up.drop(in: rows, layout: GanttViewport(), height: 54)?.placement == .before("a"))
}
