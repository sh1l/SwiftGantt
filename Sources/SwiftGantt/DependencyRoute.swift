import Foundation

/// Orthogonal finish-to-start connector. Travel along row boundaries when
/// there is no clear vertical channel between the two endpoints.
struct DependencyRoute {
  let points: [CGPoint]

  init(source: CGRect, target: CGRect, obstacles: [CGRect], entryY: CGFloat) {
    let start = CGPoint(x: source.maxX, y: source.midY)
    let end = CGPoint(x: target.minX, y: target.midY)
    let exitX = start.x + 10
    let entryX = end.x - 13
    let middle = (exitX + entryX) / 2
    let clearance: CGFloat = 9
    let blocked = obstacles.map { $0.insetBy(dx: -clearance, dy: 0) }
    if exitX <= entryX && !blocked.contains(where: { $0.minX...$0.maxX ~= middle }) {
      points = [start, CGPoint(x: middle, y: start.y), CGPoint(x: middle, y: end.y), end]
      return
    }

    // Move the lane past the entire cluster, including overlapping bars.
    var lane = exitX
    for rect in blocked.sorted(by: { $0.minX < $1.minX }) {
      if rect.minX > lane { break }
      lane = max(lane, rect.maxX)
    }
    points = [
      start, CGPoint(x: lane, y: start.y), CGPoint(x: lane, y: entryY),
      CGPoint(x: entryX, y: entryY), CGPoint(x: entryX, y: end.y), end,
    ]
  }
}
