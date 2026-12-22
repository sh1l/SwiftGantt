import UIKit

/// Advance layout and hit regions together on display refreshes.
@MainActor final class ChartMotion {
  private var link: CADisplayLink?
  private var frame: ((TimeInterval) -> Bool)?

  func stop() {
    link?.invalidate()
    link = nil
    frame = nil
  }

  func start(_ step: @escaping (TimeInterval) -> Bool) {
    stop()
    frame = step
    let display = CADisplayLink(target: self, selector: #selector(tick(_:)))
    link = display
    display.add(to: .main, forMode: .common)
  }

  @objc private func tick(_ display: CADisplayLink) {
    if frame?(display.targetTimestamp) != true { stop() }
  }

  func animate(reduced: Bool, duration: TimeInterval = 0.34, update: @escaping (CGFloat) -> Void) {
    stop()
    if reduced {
      update(1)
      return
    }
    let begin = CACurrentMediaTime()
    start { now in
      let t = min(1, max(0, (now - begin) / duration))
      update(t * t * (3 - 2 * t))
      return t < 1
    }
  }
}
