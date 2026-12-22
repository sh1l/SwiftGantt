import Foundation
import Testing

@testable import SwiftGantt

struct DragTests {
  let view = GanttViewport()
  var task: GanttRow {
    let start = view.calendar.startOfDay(for: view.origin)
    return GanttRow(id: "a", name: "Build", kind: .task(start...view.day(start, 2)))
  }

  @Test func movingTracksFractionsUntilRelease() throws {
    var drag = Drag(part: .move, row: task)
    let base = try #require(drag.preview(in: view, centerY: 30))
    for dx in [-15.5, -11.9, -1.0, 0, 1.0, 11.9, 12.1, 20.0] as [CGFloat] {
      drag.update(dx: dx, in: view)
      let rect = try #require(drag.preview(in: view, centerY: 30))
      #expect(abs(rect.minX - base.minX - dx) < 0.001)
      #expect(rect.width == base.width)
      #expect(drag.delta == Int((dx / view.scale).rounded()))
    }
  }

  @Test func resizingPreservesOppositeEdgeAcrossDayBoundary() throws {
    var left = Drag(part: .start, row: task)
    var right = Drag(part: .end, row: task)
    let base = try #require(left.preview(in: view, centerY: 12))
    for dx in [-16, -12.1, -11.9, 0, 3, 11.9, 12.1, 16] as [CGFloat] {
      left.update(dx: dx, in: view)
      right.update(dx: dx, in: view)
      let l = try #require(left.preview(in: view, centerY: 12))
      let r = try #require(right.preview(in: view, centerY: 12))
      #expect(abs(l.minX - base.minX - dx) < 0.001)
      #expect(abs(l.maxX - base.maxX) < 0.001)
      #expect(abs(r.maxX - base.maxX - dx) < 0.001)
      #expect(r.minX == base.minX)
    }
  }

  @Test func shorteningStopsAtOneDayAndCanReverse() throws {
    var drag = Drag(part: .end, row: task)
    drag.update(dx: -1000, in: view)
    let shortest = try #require(drag.preview(in: view, centerY: 0))
    #expect(shortest.width == view.scale - 2)
    #expect(drag.delta == -2)
    drag.update(dx: -1.5 * view.scale, in: view)
    let longer = try #require(drag.preview(in: view, centerY: 0))
    #expect(longer.width == shortest.width + view.scale / 2)
  }
}

extension DragTests {
  @Test func previewMatchesFinalBarEvenWhenDaysAreNarrow() throws {
    var viewport = view
    for scale in [0.5, 2, 18, 55] as [CGFloat] {
      viewport.scale = scale
      for part in [GanttRow.Edit.move, .start, .end] {
        var drag = Drag(part: part, row: task)
        drag.update(dx: 3 * scale, in: viewport)
        let dates = try #require(
          task.editedRange(part, days: drag.delta, calendar: viewport.calendar))
        #expect(drag.preview(in: viewport, centerY: 25) == viewport.bar(dates, centerY: 25))
      }
    }
  }
}
