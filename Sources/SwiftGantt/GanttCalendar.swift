import SwiftUI

extension GanttSurface {
  private func label(_ date: Date) -> String {
    date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
  }
  var dateFont: Font { .subheadline.monospacedDigit() }

  private var tickUnit: Calendar.Component {
    if view.scale >= 16 { return .day }
    if view.scale >= 9 { return .weekOfYear }
    return .month
  }

  private func ticks(_ size: CGSize, _ names: CGFloat, _ draw: (Date, CGFloat, CGFloat) -> Void) {
    let first = max(0, Int((view.offset.x - names) / view.scale))
    let unit = tickUnit
    var date =
      view.calendar.dateInterval(of: unit, for: view.day(view.origin, first))?.start ?? view.origin
    while true {
      let left = names + CGFloat(view.days(view.origin, date)) * view.scale - view.offset.x
      if left >= size.width { break }
      guard let next = view.calendar.date(byAdding: unit, value: 1, to: date), next > date else {
        break
      }
      draw(date, left, CGFloat(view.days(date, next)) * view.scale)
      date = next
    }
  }

  func drawCalendar(_ context: inout GraphicsContext, _ size: CGSize, _ names: CGFloat) {
    let left = max(0, names - view.offset.x)
    context.clip(to: Path(CGRect(x: left, y: 0, width: size.width - left, height: size.height)))
    ticks(size, names) { date, x, width in
      if tickUnit == .day && view.calendar.isDateInWeekend(date) {
        context.fill(
          Path(CGRect(x: x, y: 0, width: width, height: size.height)),
          with: .color(.secondary.opacity(0.08)))
      }
      context.fill(
        Path(CGRect(x: x, y: 0, width: 0.5, height: size.height)),
        with: .color(.secondary.opacity(0.23)))
    }
    let today = names + (CGFloat(view.days(view.origin, .now)) + 0.5) * view.scale - view.offset.x
    context.fill(
      Path(CGRect(x: today, y: 0, width: 1, height: size.height)), with: .color(.red.opacity(0.65)))
  }

  struct CalendarBar<Labels: View>: ViewModifier {
    let labels: Labels
    let height: CGFloat

    func body(content: Content) -> some View {
      if #available(iOS 26, *) {
        content.padding(.top, -height).safeAreaBar(edge: .top, spacing: 0) { labels }
      } else {
        content.overlay(alignment: .top) { labels.background(.ultraThinMaterial) }
      }
    }
  }

  func navigationHeader(_ size: CGSize) -> some View {
    ZStack(alignment: .top) {
      Canvas { context, _ in
        drawHeader(&context, size, view.nameWidth)
      }
      if let row = interaction.drag?.row, let range = span(row) {
        Text(label(range.lowerBound) + " – " + label(range.upperBound))
          .font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
          .frame(height: view.header / 2)
      }
    }
    .frame(width: size.width, height: view.header)
    .scaleEffect(view.tableZoom, anchor: .topLeading)
    .frame(
      width: size.width * view.tableZoom, height: view.header * view.tableZoom,
      alignment: .topLeading
    )
    .allowsHitTesting(false)
  }

  private func drawHeader(_ context: inout GraphicsContext, _ size: CGSize, _ names: CGFloat) {
    let left = max(0, names - view.offset.x)
    if left > 0 {
      context.draw(
        Text("Task").font(.footnote.weight(.semibold)),
        at: CGPoint(x: left - view.columnWidth + 10, y: view.header * 0.75), anchor: .leading)
      context.draw(
        Text("Start").font(.footnote.weight(.semibold)),
        at: CGPoint(x: left - dateColumn / 2, y: view.header * 0.75))
    }
    guard left < size.width else { return }
    context.clip(to: Path(CGRect(x: left, y: 0, width: size.width - left, height: view.header)))
    let sample = tickUnit == .day ? "00" : tickUnit == .weekOfYear ? "00 Sep" : "Sep"
    let unitWidth = view.scale * (tickUnit == .day ? 1 : tickUnit == .weekOfYear ? 7 : 28)
    let measured = context.resolve(Text(sample).font(dateFont)).measure(
      in: CGSize(width: 500, height: view.header))
    let stride = max(1, Int(ceil((measured.width + 3) / unitWidth)))
    ticks(size, names) { date, x, width in
      let text =
        tickUnit == .day
        ? String(view.calendar.component(.day, from: date))
        : tickUnit == .weekOfYear
          ? label(date) : date.formatted(.dateTime.month(.abbreviated).locale(locale))
      let today = view.calendar.isDateInToday(date) && tickUnit == .day
      let label = context.resolve(
        Text(text).font(dateFont).foregroundColor(today ? .red : .primary))
      let index =
        view.calendar.dateComponents([tickUnit], from: view.origin, to: date).value(for: tickUnit)
        ?? 0
      guard index.isMultiple(of: stride) else { return }
      context.draw(
        label,
        at: CGPoint(x: x + width / 2, y: view.header * 0.75))
    }
    guard interaction.drag == nil else { return }
    let first = view.day(view.origin, max(0, Int((view.offset.x - names) / view.scale)))
    let last = view.day(
      view.origin, max(0, Int((view.offset.x + size.width - names - 1) / view.scale)))
    let title =
      view.calendar.isDate(first, equalTo: last, toGranularity: .month)
      ? first.formatted(.dateTime.month(.wide).year().locale(locale))
      : (first..<last).formatted(.interval.month(.abbreviated).year().locale(locale))
    for candidate in [
      title, first.formatted(.dateTime.month(.abbreviated).year().locale(locale)),
      first.formatted(.dateTime.month(.abbreviated).locale(locale)),
    ] {
      let text = Text(candidate.prefix(1).uppercased() + candidate.dropFirst()).font(
        dateFont.weight(.semibold))
      let resolved = context.resolve(text)
      if resolved.measure(in: CGSize(width: 1000, height: view.header)).width <= size.width - left
        - 4
      {
        context.draw(resolved, at: CGPoint(x: (left + size.width) / 2, y: 17))
        break
      }
    }
  }
}
