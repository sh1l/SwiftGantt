import Foundation

/// Geometry is expressed in unscaled chart points. The scroll controller
/// converts between these coordinates and screen points at its boundary.
struct GanttViewport {
  let calendar: Calendar
  let header: CGFloat = 68
  var columnFraction: CGFloat = 1
  var columnWidth: CGFloat = 0
  var scale: CGFloat = 24
  var tableZoom: CGFloat = 1
  var origin = Date.now
  var offset = CGPoint.zero
  var scrollEnd: Date?

  init(calendar: Calendar = .current) { self.calendar = calendar }
  var nameWidth: CGFloat { columnWidth * columnFraction }
  func day(_ date: Date, _ count: Int) -> Date {
    calendar.date(byAdding: .day, value: count, to: date) ?? date
  }
  func days(_ from: Date, _ to: Date) -> Int {
    calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)
    ).day ?? 0
  }
  func scrollLimit(_ size: CGSize, scale: CGFloat, lastDate: Date?) -> CGFloat {
    let end = max(lastDate ?? origin, scrollEnd ?? origin)
    let right = nameWidth + CGFloat(max(1, days(origin, end) + 1)) * scale
    return max(0, right - size.width * 0.52)
  }

  mutating func fit(_ size: CGSize, firstDate: Date?, lastDate: Date?, showNames: Bool) {
    columnFraction = showNames ? 1 : 0
    scrollEnd = nil
    let first = firstDate ?? .now
    let last = lastDate ?? first
    origin = calendar.startOfDay(for: first)
    columnWidth = min(285, (size.width * 0.505).rounded())
    tableZoom = 1
    scale = max(
      0.1,
      min(58, (size.width - (showNames ? columnWidth : 0)) / CGFloat(max(1, days(first, last) + 1)))
    )
    offset = .zero
  }
  mutating func move(to date: Date, size: CGSize, lastDate: Date?) {
    scrollEnd = max(date, scrollEnd ?? date)
    if days(origin, date) < 0 { origin = calendar.startOfDay(for: date) }
    let width = size.width / tableZoom
    let target = (CGFloat(days(origin, date)) + 0.5) * scale + nameWidth - width / 2
    offset.x = min(
      scrollLimit(CGSize(width: width, height: 0), scale: scale, lastDate: lastDate), max(0, target)
    )
  }
  // Content coordinates are independent of the viewport. Apply one transform
  // to grid, labels, bars and hit regions, leaving the controls at native size.
  mutating func zoomTable(
    _ factor: CGFloat, from initial: (zoom: CGFloat, offset: CGPoint),
    anchor: CGPoint, viewport: CGSize, rowCount: Int, height: CGFloat, lastDate: Date?
  ) {
    let next = min(3, max(0.65, factor))
    let delta = 1 / initial.zoom - 1 / next
    let width = viewport.width / next
    let content = CGSize(width: width, height: viewport.height / next)
    let limitY = max(0, header + CGFloat(rowCount) * height - content.height)
    offset = CGPoint(
      x: min(
        scrollLimit(content, scale: scale, lastDate: lastDate),
        max(0, initial.offset.x + viewport.width * anchor.x * delta)),
      y: min(limitY, max(0, initial.offset.y + viewport.height * anchor.y * delta)))
    tableZoom = next
  }
  mutating func changeSpacing(_ factor: CGFloat, viewport: CGSize, lastDate: Date?) {
    let next = min(120, max(0.25, scale * factor))
    let size = CGSize(width: viewport.width / tableZoom, height: viewport.height / tableZoom)
    let anchor = max(0, (offset.x + size.width * 0.72 - nameWidth) / scale)
    offset.x = min(
      scrollLimit(size, scale: next, lastDate: lastDate), max(0, offset.x + anchor * (next - scale))
    )
    scale = next
  }

  func bar(
    _ range: ClosedRange<Date>, centerY y: CGFloat,
    startShift: CGFloat = 0, endShift: CGFloat = 0
  ) -> CGRect {
    let x = nameWidth + (CGFloat(days(origin, range.lowerBound)) + startShift) * scale - offset.x
    let width =
      (CGFloat(days(range.lowerBound, range.upperBound) + 1) + endShift - startShift) * scale
    return CGRect(x: x + min(1, width / 5), y: y - 16, width: max(3, width - 2), height: 32)
  }

  func row(at y: CGFloat, height: CGFloat) -> Int? {
    let distance = y - header + offset.y
    guard y >= header, distance >= 0 else { return nil }
    return Int(distance / height)
  }

  func centerY(_ row: Int, height: CGFloat) -> CGFloat {
    header + (CGFloat(row) + 0.5) * height - offset.y
  }

  func date(at x: CGFloat) -> Date? {
    let distance = x + offset.x - nameWidth
    return distance < 0 ? nil : day(origin, Int(distance / scale))
  }

  func renderedRows(
    count: Int, height: CGFloat, inset: CGFloat, viewportHeight: CGFloat,
    foldingCount: Int
  ) -> Range<Int> {
    let first = min(count, max(0, Int((offset.y - header - inset / tableZoom) / height)))
    let end = Int(ceil((offset.y + viewportHeight - header) / height)) + foldingCount + 1
    return first..<max(first, min(count, end))
  }
}
