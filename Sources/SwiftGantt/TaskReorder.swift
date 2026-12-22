import Foundation

/// A position relative to another task. The moved task joins the anchor's group.
public enum GanttTaskPlacement: Equatable, Sendable {
  case before(String)
  case after(String)
}

struct TaskReorder {
  let source: Int
  let id: String
  var y: CGFloat
  var grabOffset: CGFloat = 0

  func top(in layout: GanttViewport, height: CGFloat, available: CGFloat) -> CGFloat {
    min(max(layout.header, available - height), max(layout.header, y - grabOffset - height / 2))
  }

  func shiftedIndex(_ index: Int, drop: Drop?) -> Int {
    guard let edge = drop?.edge else { return index }
    if source < index && index < edge { return index - 1 }
    if edge <= index && index < source { return index + 1 }
    return index
  }

  func scrollSpeed(in layout: GanttViewport, available: CGFloat) -> CGFloat {
    let zone = min(48 / layout.tableZoom, (available - layout.header) / 3)
    guard zone > 0 else { return 0 }
    let up = max(0, layout.header + zone - y)
    let down = max(0, y - available + zone)
    return max(-1, min(1, (down - up) / zone)) * 360 / layout.tableZoom
  }

  struct Drop: Equatable {
    let edge: Int
    let placement: GanttTaskPlacement
  }

  /// Use task IDs instead of array offsets so collapsed descendants do not
  /// affect the destination in the caller's full schedule.
  func drop(in rows: [GanttRow], layout: GanttViewport, height: CGFloat) -> Drop? {
    guard rows.indices.contains(source), rows[source].id == id else { return nil }
    let position = (y - grabOffset + layout.offset.y - layout.header) / height
    var edge = max(0, min(rows.count, Int(position.rounded())))
    // At the scroll limits the finger can pass the first group or the last milestone.
    if edge == 0 {
      edge = rows.firstIndex { !$0.group && !$0.point } ?? source
    } else if edge == rows.count {
      edge = (rows.lastIndex { !$0.group && !$0.point } ?? source) + 1
    }
    guard edge != source, edge != source + 1 else { return nil }
    if edge < rows.count, case .task = rows[edge].kind {
      return Drop(edge: edge, placement: .before(rows[edge].id))
    }
    if edge > 0, case .task = rows[edge - 1].kind {
      return Drop(edge: edge, placement: .after(rows[edge - 1].id))
    }
    return nil
  }
}
