import SwiftUI

struct GanttInteraction {
  var drag: Drag?
  var settling: Drag?
  var reordering: TaskReorder?
  var selectedBar: String?
  var editEnded = ContinuousClock.Instant.now - .seconds(1)
  var pinch: (zoom: CGFloat, offset: CGPoint)?
  var allowsTap: Bool {
    drag == nil && reordering == nil && editEnded.duration(to: .now) > .milliseconds(120)
  }
}
struct Drag {
  let part: GanttRow.Edit
  let row: GanttRow
  // Keep the finger's exact displacement in calendar-day units. Only the
  // date label, haptics and committed range need an integer number of days.
  var displacement: CGFloat = 0
  var delta: Int { Int(displacement.rounded()) }

  mutating func update(dx: CGFloat, in viewport: GanttViewport) {
    guard let range = row.range else { return }
    let days = dx / viewport.scale
    switch part {
    case .move: displacement = days
    case .start:
      displacement = min(days, CGFloat(viewport.days(range.lowerBound, range.upperBound)))
    case .end: displacement = max(days, -CGFloat(viewport.days(range.lowerBound, range.upperBound)))
    }
  }

  func preview(in viewport: GanttViewport, centerY: CGFloat) -> CGRect? {
    guard let range = row.range else { return nil }
    return viewport.bar(
      range, centerY: centerY,
      startShift: part == .end ? 0 : displacement,
      endShift: part == .start ? 0 : displacement)
  }
}

extension GanttSurface {
  func span(_ row: GanttRow) -> ClosedRange<Date>? {
    guard let drag = interaction.drag, drag.row.id == row.id else { return row.range }
    return row.editedRange(drag.part, days: drag.delta, calendar: view.calendar)
  }

  func bar(_ row: GanttRow, _ y: CGFloat) -> CGRect? {
    if let active = interaction.drag ?? interaction.settling, active.row.id == row.id {
      return active.preview(in: view, centerY: y)
    }
    guard let range = row.range else { return nil }
    return view.bar(range, centerY: y)
  }
  private var handleReach: CGFloat { 38 / view.tableZoom }

  private func handle(at point: CGPoint, rect: CGRect) -> GanttRow.Edit? {
    guard abs(point.y - rect.midY) <= min(height / 2, 22 / view.tableZoom) else { return nil }
    if point.x < rect.minX && point.x >= rect.minX - handleReach { return .start }
    if point.x > rect.maxX && point.x <= rect.maxX + handleReach { return .end }
    return nil
  }

  func edit(at p: CGPoint, in list: [GanttRow], resize: Bool) -> Drag? {
    guard folding == nil, interaction.pinch == nil, let i = view.row(at: p.y, height: height),
      list.indices.contains(i), canEdit(list[i]),
      let rect = bar(list[i], view.centerY(i, height: height))
    else { return nil }
    if resize {
      guard interaction.selectedBar == list[i].id, let part = handle(at: p, rect: rect) else {
        return nil
      }
      return Drag(part: part, row: list[i])
    }
    guard rect.insetBy(dx: -max(0, (32 / view.tableZoom - rect.width) / 2), dy: -6).contains(p)
    else {
      return nil
    }
    return Drag(part: .move, row: list[i])
  }

  func createEvent(at p: CGPoint, in list: [GanttRow]) {
    guard let date = view.date(at: p.x), folding == nil, let i = view.row(at: p.y, height: height)
    else { return }
    if list.indices.contains(i),
      let rect = bar(list[i], view.centerY(i, height: height)),
      rect.insetBy(dx: 0, dy: -6).contains(p)
    {
      return
    }
    onNewEvent?(date)
  }

}
