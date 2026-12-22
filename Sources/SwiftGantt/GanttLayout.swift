import Foundation

/// Prepared by the outer view when data or collapsed groups change.
/// Scrolling and pinch updates only invalidate the inner view.
struct GanttLayout {
  let rows: [GanttRow]
  let links: [(source: Int, target: Int)]

  init(_ all: [GanttRow], folded: Set<String>) {
    let visible = all.visibleRows(folded: folded)
    rows = visible
    let positions = Dictionary(uniqueKeysWithValues: visible.enumerated().map { ($1.id, $0) })
    links = visible.enumerated().compactMap { index, row in
      guard let id = row.predecessor, let source = positions[id], source != index else {
        return nil
      }
      return (source, index)
    }
  }
}

// Every layer uses the same fractional row boundaries during a fold.
struct FoldLayout {
  let children: Range<Int>
  let fraction: CGFloat
  let height: CGFloat
  let origin: CGFloat

  init(
    _ rows: [GanttRow], _ id: String?, _ fraction: CGFloat, _ height: CGFloat, _ origin: CGFloat
  ) {
    self.height = height
    self.origin = origin
    self.fraction = fraction
    if let id, let parent = rows.firstIndex(where: { $0.id == id }) {
      let start = parent + 1
      let end = rows[start...].firstIndex { $0.depth <= rows[parent].depth } ?? rows.count
      children = start..<end
    } else {
      children = 0..<0
    }
  }
  func factor(_ i: Int) -> CGFloat { children.contains(i) ? fraction : 1 }
  func edge(_ i: Int) -> CGFloat {
    let count = min(children.count, max(0, i - children.lowerBound))
    return origin + (CGFloat(i) - CGFloat(count) * (1 - fraction)) * height
  }
  func mid(_ i: Int) -> CGFloat { edge(i) + height * factor(i) / 2 }
}
