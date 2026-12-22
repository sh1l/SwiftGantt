import SwiftUI

// Adaptation of SVAR Gantt (apps/widget/src/themes/Willow.svelte,
// components/chart/Bars.svelte and Links.svelte). MIT, see SVAR-LICENSE.txt.
// https://github.com/svar-widgets/gantt
private enum Willow {
  static let task = Color(red: 57 / 255, green: 131 / 255, blue: 235 / 255)
  static let taskFill = Color(red: 31 / 255, green: 107 / 255, blue: 217 / 255)
  static let summary = Color(red: 0, green: 186 / 255, blue: 148 / 255)
  static let summaryFill = Color(red: 9 / 255, green: 159 / 255, blue: 129 / 255)
  static let milestone = Color(red: 173 / 255, green: 68 / 255, blue: 171 / 255)
  static let link = Color.secondary
}

/// The time axis uses calendar days, including both endpoints of each task.
public struct GanttChart: View {
  private let rows: [GanttRow]
  private let firstDate: Date?
  private let lastDate: Date?
  @Binding private var focus: Date?
  private let showNames: Bool
  private let showsToolbar: Bool
  private let onSelect: (String) -> Void
  private let onNewEvent: ((Date) -> Void)?
  private let onMove: ((String, ClosedRange<Date>) -> Void)?
  @Environment(\.locale) private var locale

  /// Pass unique row IDs. Supply onMove to enable dragging and resizing tasks.
  public init(
    rows: [GanttRow], focus: Binding<Date?> = .constant(nil),
    showNames: Bool = true, showsToolbar: Bool = true,
    onSelect: @escaping (String) -> Void = { _ in },
    onNewEvent: ((Date) -> Void)? = nil,
    onMove: ((String, ClosedRange<Date>) -> Void)? = nil
  ) {
    var ids = Set<String>()
    self.rows = rows.filter { ids.insert($0.id).inserted }
    firstDate = self.rows.compactMap(\.start).min()
    lastDate = self.rows.compactMap(\.end).max()
    self._focus = focus
    self.showNames = showNames
    self.showsToolbar = showsToolbar
    self.onSelect = onSelect
    self.onNewEvent = onNewEvent
    self.onMove = onMove
    self._columnFraction = State(initialValue: showNames ? 1 : 0)
  }

  private func canEdit(_ row: GanttRow) -> Bool {
    onMove != nil && !row.group && !row.point && row.range != nil
  }

  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.displayScale) private var displayScale
  @State private var folded: Set<String> = []
  @State private var folding: (id: String, fraction: CGFloat, closing: Bool)?
  @State private var foldTask: Task<Void, Never>?
  @State private var columnTask: Task<Void, Never>?
  @State private var columnFraction: CGFloat = 1
  @State private var scale: CGFloat = 24
  @State private var offset: CGPoint = .zero
  @State private var origin = Date.now
  @State private var initialized = false
  @State private var drag: Drag?
  @State private var editEnded = ContinuousClock.Instant.now - .seconds(1)
  @State private var selectedBar: String?
  @State private var scrollEnd: Date?
  @State private var pinch: (zoom: CGFloat, offset: CGPoint)?
  @State private var tableZoom: CGFloat = 1
  @State private var columnWidth: CGFloat = 0
  @State private var daysOnly = false
  @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 54
  private let header: CGFloat = 68
  private let dateColumn: CGFloat = 62
  private let calendar = Calendar.current

  private struct Drag {
    let part: GanttRow.Edit
    let row: GanttRow
    var delta = 0
  }

  private var visible: [GanttRow] {
    rows.visibleRows(folded: folded)
  }

  private var nameWidth: CGFloat { columnWidth * columnFraction }
  private func day(_ date: Date, _ count: Int) -> Date {
    calendar.date(byAdding: .day, value: count, to: date) ?? date
  }
  private func days(_ from: Date, _ to: Date) -> Int {
    calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)
    ).day ?? 0
  }
  private func label(_ date: Date) -> String {
    date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
  }

  private func scrollLimit(_ size: CGSize, scale: CGFloat) -> CGFloat {
    let end = max(lastDate ?? origin, scrollEnd ?? origin)
    let right = nameWidth + CGFloat(max(1, days(origin, end) + 1)) * scale
    return max(0, right - size.width * 0.52)
  }

  private func fit(_ size: CGSize) {
    columnTask?.cancel()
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
  private func move(to date: Date, size: CGSize) {
    scrollEnd = max(date, scrollEnd ?? date)
    if days(origin, date) < 0 { origin = calendar.startOfDay(for: date) }
    let width = size.width / tableZoom
    let target = (CGFloat(days(origin, date)) + 0.5) * scale + nameWidth - width / 2
    offset.x = min(scrollLimit(CGSize(width: width, height: 0), scale: scale), max(0, target))
  }
  // Content coordinates are independent of the viewport. Apply one transform
  // to grid, labels, bars and hit regions, leaving the controls at native size.
  private func zoomTable(
    _ factor: CGFloat, from initial: (zoom: CGFloat, offset: CGPoint),
    anchor: UnitPoint, viewport: CGSize
  ) {
    let next = min(3, max(0.65, factor))
    let delta = 1 / initial.zoom - 1 / next
    let width = viewport.width / next
    let content = CGSize(width: width, height: viewport.height / next)
    let limitY = max(0, header + CGFloat(visible.count) * height - content.height)
    offset = CGPoint(
      x: min(
        scrollLimit(content, scale: scale),
        max(0, initial.offset.x + viewport.width * anchor.x * delta)),
      y: min(limitY, max(0, initial.offset.y + viewport.height * anchor.y * delta)))
    tableZoom = next
  }

  // Button zoom preserves the leading edges when the plan is already at its origin.
  private func setZoom(_ value: CGFloat, viewport: CGSize) {
    let anchor = UnitPoint(x: offset.x == 0 ? 0 : 0.5, y: offset.y == 0 ? 0 : 0.5)
    zoomTable(value, from: (tableZoom, offset), anchor: anchor, viewport: viewport)
  }

  private func changeSpacing(_ factor: CGFloat, viewport: CGSize) {
    let next = min(120, max(0.25, scale * factor))
    let size = CGSize(width: viewport.width / tableZoom, height: viewport.height / tableZoom)
    let anchor = max(0, (offset.x + size.width * 0.72 - nameWidth) / scale)
    offset.x = min(scrollLimit(size, scale: next), max(0, offset.x + anchor * (next - scale)))
    scale = next
  }

  public var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let inset = proxy.safeAreaInsets.top
      // Draw through the bottom safe area but keep the last row reachable above the toolbar.
      let viewport = CGSize(width: size.width, height: size.height + proxy.safeAreaInsets.bottom)
      let content = CGSize(width: size.width / tableZoom, height: viewport.height / tableZoom)
      let list = visible
      let extent = CGSize(
        width: size.width + scrollLimit(content, scale: scale) * tableZoom,
        height: inset + max(size.height, (header + CGFloat(list.count) * height) * tableZoom)
          + proxy.safeAreaInsets.bottom)
      let gridFrame = proxy.frame(in: .global)
        .divided(atDistance: (header + CGFloat(list.count) * height) * tableZoom, from: .minYEdge)
        .slice

      TimelineScroll(
        offset: $offset, topInset: inset, zoom: tableZoom, extent: extent,
        resizing: { edit(at: $0, in: list, size: content, resize: true) != nil },
        begin: { point, resize in
          drag = edit(at: point, in: list, size: content, resize: resize)
          selectedBar = drag?.row.id
          return drag != nil
        },
        change: { dx in drag?.delta = Int((dx / scale).rounded()) },
        finish: { point, cancelled in
          defer {
            editEnded = .now
            drag = nil
          }
          guard !cancelled, pinch == nil else { return }
          if let row = drag?.row, let range = span(row) {
            if range.lowerBound != row.start || range.upperBound != row.end {
              onMove?(row.id, range)
            }
          } else if let point {
            createEvent(at: point, in: list, size: content)
          }
        },
        scroll: { selectedBar = nil },
        magnify: { factor, anchor in
          guard let factor else {
            pinch = nil
            return
          }
          drag = nil
          if pinch == nil { pinch = (tableZoom, offset) }
          if let pinch {
            zoomTable(pinch.zoom * factor, from: pinch, anchor: anchor, viewport: viewport)
          }
        },
        visibleFrame: gridFrame,
        chart: table(
          list, size: content, inset: inset, bottomInset: proxy.safeAreaInsets.bottom / tableZoom
        )
        .scaleEffect(tableZoom, anchor: .topLeading)
        .frame(width: size.width, height: viewport.height, alignment: .topLeading)
        .padding(.top, inset)
        .clipped()
      )
      .frame(width: size.width, height: viewport.height + inset)
      .padding(.top, -inset)
      .modifier(CalendarBar(labels: navigationHeader(content), height: header * tableZoom))
      .toolbar { if showsToolbar { controls(size) } }
      .onAppear {
        if !initialized {
          fit(size)
          initialized = true
          if let date = focus {
            move(to: date, size: size)
            focus = nil
          }
        }
      }
      .onDisappear {
        foldTask?.cancel()
        columnTask?.cancel()
        finishFold()
        columnFraction = showNames ? 1 : 0
      }
      .onChange(of: size.width) { fit(size) }
      .onChange(of: showNames) { slideColumn(size) }
      .onChange(of: focus) { _, date in
        if let date {
          move(to: date, size: size)
          focus = nil
        }
      }
      .onChange(of: rows) { old, _ in
        if old.compactMap(\.start).isEmpty { fit(size) }
        if let first = firstDate, days(origin, first) < 0 {
          origin = calendar.startOfDay(for: first)
          offset.x = 0
        }
        offset.y = min(
          offset.y, max(0, CGFloat(list.count) * height + header - size.height / tableZoom))
      }
    }
  }

  @ToolbarContentBuilder
  private func controls(_ viewport: CGSize) -> some ToolbarContent {
    ToolbarItem(placement: .bottomBar) {
      Button("Today", systemImage: "calendar") { move(to: .now, size: viewport) }
    }
    if #available(iOS 26, *) {
      ToolbarSpacer(.fixed, placement: .bottomBar)
    }
    ToolbarItem(placement: .bottomBar) {
      Button("Fit") { fit(viewport) }
        .accessibilityLabel("Fit entire schedule")
    }
    ToolbarItem(placement: .bottomBar) { Spacer() }
    ToolbarItem(placement: .bottomBar) {
      HStack(spacing: 0) {
        zoomButton("minus", "Zoom out", 0.8, viewport)
        Menu {
          Picker("Zoom", selection: $daysOnly) {
            Text("Entire chart").tag(false)
            Text("Day width").tag(true)
          }
          Button("Reset to 100%") {
            daysOnly = false
            setZoom(1, viewport: viewport)
          }
        } label: {
          HStack(spacing: 3) {
            Text(daysOnly ? "Days" : "\(Int((tableZoom * 100).rounded()))%")
              .font(.footnote.bold()).monospacedDigit()
            Image(systemName: "chevron.down").font(.caption2.bold())
          }.frame(width: 58, height: 44)
        }.accessibilityLabel("Chart zoom")
        zoomButton("plus", "Zoom in", 1.25, viewport)
      }.buttonStyle(.plain).fixedSize()
    }
  }

  private func zoomButton(_ icon: String, _ title: String, _ factor: CGFloat, _ viewport: CGSize)
    -> some View
  {
    Button {
      if daysOnly {
        changeSpacing(factor, viewport: viewport)
      } else {
        setZoom(tableZoom * factor, viewport: viewport)
      }
    } label: {
      Image(systemName: icon).frame(width: 42, height: 44).contentShape(.rect)
    }.accessibilityLabel(title)
      .disabled(!daysOnly && (factor < 1 ? tableZoom <= 0.65 : tableZoom >= 3))
  }

  private func span(_ row: GanttRow) -> ClosedRange<Date>? {
    guard let drag, drag.row.id == row.id else { return row.range }
    return row.editedRange(drag.part, days: drag.delta, calendar: calendar)
  }

  private func bar(_ row: GanttRow, _ y: CGFloat, _ size: CGSize) -> CGRect? {
    guard let range = span(row) else { return nil }
    let x = nameWidth + CGFloat(days(origin, range.lowerBound)) * scale - offset.x
    let width = CGFloat(days(range.lowerBound, range.upperBound) + 1) * scale
    return CGRect(x: x + min(1, width / 5), y: y - 16, width: max(3, width - 2), height: 32)
  }

  private func table(_ list: [GanttRow], size: CGSize, inset: CGFloat, bottomInset: CGFloat)
    -> some View
  {
    let available = CGSize(width: size.width, height: max(0, size.height - bottomInset))
    let names = nameWidth
    let layout = FoldLayout(list, folding?.id, folding?.fraction ?? 1, height, header - offset.y)
    let top = max(0, Int((offset.y - header - inset / tableZoom) / height))
    let last = min(list.count, top + Int(size.height / height) + layout.children.count + 2)
    return ZStack(alignment: .topLeading) {
      Color(.systemBackground)
      Canvas { context, _ in
        let bottom = min(size.height, layout.edge(list.count))
        context.clip(
          to: Path(CGRect(x: 0, y: header, width: size.width, height: max(0, bottom - header))))

        drawCalendar(&context, size, names)
        drawLinks(&context, list, size, layout)
      }.allowsHitTesting(false)
      ForEach(top..<max(top, last), id: \.self) { i in
        let row = list[i]
        let fraction = layout.factor(i)
        ZStack(alignment: .topLeading) {
          if let rect = bar(row, height / 2, size) {
            marker(row, rect, available)
          } else if columnFraction < 1 {
            Button {
              onSelect(row.id)
            } label: {
              Label(row.name + " · Set dates", systemImage: "calendar.badge.plus")
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1).padding(.horizontal)
                .frame(width: size.width, height: 44, alignment: .leading)
            }.offset(x: names - offset.x, y: height / 2 - 22).opacity(1 - columnFraction)
          }
          if offset.x < names {
            nameCell(row, columnWidth, available).offset(x: names - columnWidth - offset.x)
          }
          if canEdit(row), selectedBar == row.id, let rect = bar(row, height / 2, size) {
            handles(rect)
          }
        }
        .frame(width: size.width, height: height, alignment: .topLeading)
        .frame(height: height * fraction)
        .clipped()
        .opacity(min(1, fraction * 1.6))
        .allowsHitTesting(fraction == 1)
        .offset(y: layout.edge(i))
      }
      Canvas { context, _ in
        // A single pixel-aligned layer spans both columns, including section boundaries.
        let bottom = min(size.height, layout.edge(list.count))
        let pixel = 1 / (displayScale * tableZoom)
        let ink = GraphicsContext.Shading.color(.primary.opacity(0.20))
        for i in top...max(top, last) {
          let y = layout.edge(i)
          if y > header && (i == 0 || layout.factor(i - 1) * height > 1) {
            context.fill(
              Path(
                CGRect(
                  x: 0, y: (y * displayScale).rounded() / displayScale,
                  width: size.width, height: pixel)), with: ink)
          }
        }
        let x = ((names - offset.x) * displayScale).rounded() / displayScale
        if x > 0 {
          for column in [x - dateColumn, x] {
            context.fill(
              Path(CGRect(x: column, y: header, width: pixel, height: max(0, bottom - header))),
              with: ink)
          }
        }
      }.allowsHitTesting(false)
      // Keep taps off rows passing behind the header while preserving scroll gestures.
      Color.clear.frame(height: header).contentShape(.rect)
    }
    .frame(width: size.width, height: size.height, alignment: .topLeading)
    .contentShape(.rect)
    .accessibilityElement(children: .contain)
    .sensoryFeedback(.selection, trigger: drag?.delta)
    .onChange(of: showNames) { selectedBar = nil }
  }

  private func nameCell(_ row: GanttRow, _ width: CGFloat, _ size: CGSize) -> some View {
    HStack(spacing: 0) {
      if row.group {
        Button {
          toggleGroup(row, size)
        } label: {
          Image(systemName: "arrowtriangle.right.fill")
            .rotationEffect(.degrees(90 * openness(row)))
            .font(.system(size: 9)).foregroundStyle(.secondary)
            .frame(width: 26, height: 44).contentShape(.rect)
        }.accessibilityLabel(folded.contains(row.id) ? "Expand group" : "Collapse group")
      }
      Button {
        onSelect(row.id)
      } label: {
        HStack(spacing: 0) {
          Text(row.name)
            .font(.subheadline.weight(row.group ? .semibold : .regular))
            .multilineTextAlignment(.leading).lineLimit(2)
            .padding(.leading, row.group ? 0 : 10 + min(30, CGFloat(row.depth) * 14))
            .padding(.trailing, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
          Text(
            span(row)?.lowerBound.formatted(
              .dateTime.day(.twoDigits).month(.twoDigits).locale(locale)) ?? "＋"
          )
          .font(dateFont).lineLimit(1)
          .frame(width: dateColumn)
        }.frame(height: height).contentShape(.rect)
      }
    }.buttonStyle(.plain).frame(width: width, height: height)
  }

  private func drawLinks(
    _ context: inout GraphicsContext, _ list: [GanttRow], _ size: CGSize, _ layout: FoldLayout
  ) {
    guard list.contains(where: { $0.predecessor != nil }) else { return }
    let index = Dictionary(uniqueKeysWithValues: list.enumerated().map { ($1.id, $0) })
    for (i, row) in list.enumerated() {
      guard let predecessor = row.predecessor, let j = index[predecessor],
        let source = bar(list[j], layout.mid(j), size),
        let target = bar(row, layout.mid(i), size)
      else { continue }
      guard max(source.maxY, target.maxY) >= header - height,
        min(source.minY, target.minY) <= size.height + height
      else { continue }
      var context = context
      context.opacity *= min(layout.factor(i), layout.factor(j))
      let between = (min(i, j) + 1)..<max(i, j)
      let obstacles = between.compactMap { k in
        layout.factor(k) > 0 ? bar(list[k], layout.mid(k), size) : nil
      }
      let route = DependencyRoute(
        source: source, target: target, obstacles: obstacles,
        entryY: layout.edge(i > j ? i : i + 1))
      let highlighted = selectedBar == row.id || selectedBar == predecessor
      let ink: GraphicsContext.Shading = .color(highlighted ? .accentColor : Willow.link)
      let end = target.minX
      var path = Path()
      path.move(to: route.points[0])
      for index in 1..<(route.points.count - 1) {
        path.addArc(
          tangent1End: route.points[index], tangent2End: route.points[index + 1], radius: 4)
      }
      path.addLine(to: CGPoint(x: end - 4, y: target.midY))
      context.stroke(path, with: ink, lineWidth: highlighted ? 2.3 : 1.6)
      var arrow = Path()
      arrow.move(to: CGPoint(x: end, y: target.midY))
      arrow.addLine(to: CGPoint(x: end - 7, y: target.midY - 4))
      arrow.addLine(to: CGPoint(x: end - 7, y: target.midY + 4))
      arrow.closeSubpath()
      context.fill(arrow, with: ink)
    }
  }

  // Every layer uses the same fractional row boundaries during a fold.
  private struct FoldLayout {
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

  private func openness(_ row: GanttRow) -> CGFloat {
    if let folding, folding.id == row.id { return folding.fraction }
    return folded.contains(row.id) ? 0 : 1
  }

  private func finishFold() {
    if let folding, folding.closing { folded.insert(folding.id) }
    folding = nil
  }

  private func animateLayout(_ update: @escaping @MainActor (CGFloat) -> Void) -> Task<Void, Never>
  {
    Task { @MainActor in
      let clock = ContinuousClock()
      let start = clock.now
      while !Task.isCancelled {
        let elapsed = start.duration(to: clock.now).components
        let t =
          reduced
          ? 1 : min(1, (Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18) / 0.34)
        update(t * t * (3 - 2 * t))
        if t == 1 { return }
        try? await Task.sleep(for: .milliseconds(8))
      }
    }
  }

  private func toggleGroup(_ row: GanttRow, _ size: CGSize) {
    foldTask?.cancel()
    if folding?.id != row.id { finishFold() }
    let from = openness(row)
    let closing = folding.map { !$0.closing } ?? !folded.contains(row.id)
    folded.remove(row.id)
    let list = visible
    let layout = FoldLayout(list, row.id, closing ? 0 : 1, height, header)
    let startY = offset.y
    let endY = min(startY, max(0, layout.edge(list.count) - size.height))
    folding = (row.id, from, closing)
    foldTask = animateLayout { t in
      offset.y = startY + (endY - startY) * t
      folding = (row.id, from + ((closing ? 0 : 1) - from) * t, closing)
      if t == 1 { finishFold() }
    }
  }

  private func slideColumn(_ size: CGSize) {
    columnTask?.cancel()
    let from = columnFraction
    let to: CGFloat = showNames ? 1 : 0
    let startScale = scale
    let endScale = min(
      120, startScale * (size.width - columnWidth * to) / max(1, size.width - columnWidth * from))
    let startX = offset.x
    columnTask = animateLayout { t in
      columnFraction = from + (to - from) * t
      scale = startScale + (endScale - startScale) * t
      offset.x = startX * (1 - t)
    }
  }

  @ViewBuilder private func marker(_ row: GanttRow, _ rect: CGRect, _ size: CGSize) -> some View {
    let color = row.group ? Willow.summary : Willow.task
    // Fade out the old label before showing the other alignment.
    let inlineOpacity = max(0, columnFraction * 2 - 1)
    let timelineOpacity = max(0, 1 - columnFraction * 2)
    // Choose placement in document coordinates. Clipping the viewport must
    // never make a label jump to the opposite end of its bar.
    let textWidth = ceil(
      (row.name as NSString).size(withAttributes: [
        .font: UIFont.preferredFont(forTextStyle: .subheadline)
      ]).width)
    let required = textWidth + (row.group ? 70 : 18)
    let inside = !row.point && rect.width >= required
    let availableBefore = rect.minX + offset.x - nameWidth
    let layoutWidth = size.width * tableZoom
    let before =
      availableBefore > layoutWidth - (rect.maxX + offset.x) && availableBefore > required + 16
    let gap: CGFloat = before && row.predecessor != nil ? 18 : 11
    let labelWidth = inside ? rect.width : min(required + 8, max(0, layoutWidth - 24))
    let center =
      inside
      ? rect.midX : before ? rect.minX - labelWidth / 2 - gap : rect.maxX + labelWidth / 2 + gap

    Button {
      guard drag == nil, editEnded.duration(to: .now) > .milliseconds(120) else { return }
      if canEdit(row) && selectedBar != row.id {
        selectedBar = row.id
      } else if row.group && !showNames {
        toggleGroup(row, size)
      } else {
        onSelect(row.id)
      }
    } label: {
      ZStack {
        if row.point {
          RoundedRectangle(cornerRadius: 3).fill(Willow.milestone)
            .frame(width: 17, height: 17).rotationEffect(.degrees(45))
        } else {
          ZStack(alignment: .leading) {
            Rectangle().fill(color)
            Rectangle().fill(row.group ? Willow.summaryFill : Willow.taskFill)
              .frame(width: rect.width * CGFloat(row.completion))
          }
          .frame(width: rect.width, height: 31)
          .clipShape(.rect(cornerRadius: 3))
          .overlay {
            if columnFraction > 0 && row.group && rect.width >= 44 {
              Text(row.progress).font(.footnote.bold()).lineLimit(1).foregroundStyle(.white)
                .opacity(inlineOpacity)
            } else if columnFraction > 0 && inside {
              Text(row.name).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                .padding(.horizontal, 6).lineLimit(1).opacity(inlineOpacity)
            }
          }
        }
      }.frame(width: rect.width, height: 44)
        .contentShape(Rectangle().inset(by: -max(0, (32 / tableZoom - rect.width) / 2)))
    }.buttonStyle(.plain)
      .accessibilityLabel(row.name)
      .accessibilityHint(canEdit(row) ? "Tap to resize or hold to move. Tap again to open." : "")
      .accessibilityIdentifier("ganttBar-" + row.name)
      .position(x: rect.midX, y: rect.midY)

    if columnFraction < 1 {
      HStack(spacing: 5) {
        if row.group {
          Image(systemName: "chevron.right")
            .rotationEffect(.degrees(90 * openness(row)))
            .font(.caption.bold())
        }
        Text(row.name).lineLimit(1)
          .font(.subheadline.weight(row.group ? .semibold : .medium))
        if row.group && inside {
          Spacer(minLength: 0)
          Text(row.progress).font(.footnote.bold()).monospacedDigit().lineLimit(1)
            .padding(.horizontal, 6).padding(.vertical, 3).background(
              .black.opacity(0.12), in: Capsule())
        }
      }.foregroundStyle(inside ? Color.white : Color.primary).padding(.horizontal, inside ? 7 : 4)
        .frame(width: labelWidth, height: 44, alignment: inside || !before ? .leading : .trailing)
        .contentShape(.rect)
        .onTapGesture {
          if row.group { toggleGroup(row, size) } else { onSelect(row.id) }
        }
        .opacity(selectedBar == row.id && !inside ? 0 : timelineOpacity)
        .allowsHitTesting(!inside && !showNames)
        .accessibilityHidden(true)
        .position(x: center, y: rect.midY)
    }
  }

  private var handleReach: CGFloat { 38 / tableZoom }

  @ViewBuilder private func handles(_ rect: CGRect) -> some View {
    ForEach([-1, 1], id: \.self) { side in
      let edge = side < 0 ? rect.minX : rect.maxX
      let x = edge + CGFloat(side) * 8 / tableZoom
      Capsule()
        .fill(Willow.taskFill)
        .frame(width: 4 / tableZoom, height: min(24 / tableZoom, 28))
        .background {
          Capsule().fill(Color(.systemBackground)).padding(-1.5 / tableZoom)
        }
        .position(x: x, y: rect.midY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
  }

  private func handle(at point: CGPoint, rect: CGRect) -> GanttRow.Edit? {
    guard abs(point.y - rect.midY) <= min(height / 2, 22 / tableZoom) else { return nil }
    if point.x < rect.minX && point.x >= rect.minX - handleReach { return .start }
    if point.x > rect.maxX && point.x <= rect.maxX + handleReach { return .end }
    return nil
  }

  private func edit(at p: CGPoint, in list: [GanttRow], size: CGSize, resize: Bool) -> Drag? {
    let i = Int((p.y - header + offset.y) / height)
    guard folding == nil, pinch == nil, p.y >= header, list.indices.contains(i), canEdit(list[i]),
      let rect = bar(list[i], header + (CGFloat(i) + 0.5) * height - offset.y, size)
    else { return nil }
    if resize {
      guard selectedBar == list[i].id, let part = handle(at: p, rect: rect) else { return nil }
      return Drag(part: part, row: list[i])
    }
    guard rect.insetBy(dx: -max(0, (32 / tableZoom - rect.width) / 2), dy: -6).contains(p) else {
      return nil
    }
    return Drag(part: .move, row: list[i])
  }

  private func createEvent(at p: CGPoint, in list: [GanttRow], size: CGSize) {
    let x = p.x + offset.x - nameWidth
    guard x >= 0, folding == nil, p.y > header else { return }
    let i = Int((p.y + offset.y - header) / height)
    if list.indices.contains(i),
      let rect = bar(list[i], header + (CGFloat(i) + 0.5) * height - offset.y, size),
      rect.insetBy(dx: 0, dy: -6).contains(p)
    {
      return
    }
    onNewEvent?(day(origin, Int(x / scale)))
  }

  private var dateFont: Font { .subheadline.monospacedDigit() }

  private var tickUnit: Calendar.Component {
    if scale >= 16 { return .day }
    if scale >= 9 { return .weekOfYear }
    return .month
  }

  private func ticks(_ size: CGSize, _ names: CGFloat, _ draw: (Date, CGFloat, CGFloat) -> Void) {
    let first = max(0, Int((offset.x - names) / scale))
    let unit = tickUnit
    var date = calendar.dateInterval(of: unit, for: day(origin, first))?.start ?? origin
    while true {
      let left = names + CGFloat(days(origin, date)) * scale - offset.x
      if left >= size.width { break }
      guard let next = calendar.date(byAdding: unit, value: 1, to: date), next > date else { break }
      draw(date, left, CGFloat(days(date, next)) * scale)
      date = next
    }
  }

  private func drawCalendar(_ context: inout GraphicsContext, _ size: CGSize, _ names: CGFloat) {
    let left = max(0, names - offset.x)
    context.clip(to: Path(CGRect(x: left, y: 0, width: size.width - left, height: size.height)))
    ticks(size, names) { date, x, width in
      if tickUnit == .day && calendar.isDateInWeekend(date) {
        context.fill(
          Path(CGRect(x: x, y: 0, width: width, height: size.height)),
          with: .color(.secondary.opacity(0.08)))
      }
      context.fill(
        Path(CGRect(x: x, y: 0, width: 0.5, height: size.height)),
        with: .color(.secondary.opacity(0.23)))
    }
    let today = names + (CGFloat(days(origin, .now)) + 0.5) * scale - offset.x
    context.fill(
      Path(CGRect(x: today, y: 0, width: 1, height: size.height)), with: .color(.red.opacity(0.65)))
  }

  private struct CalendarBar<Labels: View>: ViewModifier {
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

  private func navigationHeader(_ size: CGSize) -> some View {
    ZStack(alignment: .top) {
      Canvas { context, _ in
        drawHeader(&context, size, nameWidth)
      }
      if let row = drag?.row, let range = span(row) {
        Text(label(range.lowerBound) + " – " + label(range.upperBound))
          .font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
          .frame(height: header / 2)
      }
    }
    .frame(width: size.width, height: header)
    .scaleEffect(tableZoom, anchor: .topLeading)
    .frame(width: size.width * tableZoom, height: header * tableZoom, alignment: .topLeading)
    .allowsHitTesting(false)
  }

  private func drawHeader(_ context: inout GraphicsContext, _ size: CGSize, _ names: CGFloat) {
    let left = max(0, names - offset.x)
    if left > 0 {
      context.draw(
        Text("Task").font(.footnote.weight(.semibold)),
        at: CGPoint(x: left - columnWidth + 10, y: header * 0.75), anchor: .leading)
      context.draw(
        Text("Start").font(.footnote.weight(.semibold)),
        at: CGPoint(x: left - dateColumn / 2, y: header * 0.75))
    }
    guard left < size.width else { return }
    context.clip(to: Path(CGRect(x: left, y: 0, width: size.width - left, height: header)))
    let sample = tickUnit == .day ? "00" : tickUnit == .weekOfYear ? "00 Sep" : "Sep"
    let unitWidth = scale * (tickUnit == .day ? 1 : tickUnit == .weekOfYear ? 7 : 28)
    let measured = context.resolve(Text(sample).font(dateFont)).measure(
      in: CGSize(width: 500, height: header))
    let stride = max(1, Int(ceil((measured.width + 3) / unitWidth)))
    ticks(size, names) { date, x, width in
      let text =
        tickUnit == .day
        ? String(calendar.component(.day, from: date))
        : tickUnit == .weekOfYear
          ? label(date) : date.formatted(.dateTime.month(.abbreviated).locale(locale))
      let today = calendar.isDateInToday(date) && tickUnit == .day
      let label = context.resolve(
        Text(text).font(dateFont).foregroundColor(today ? .red : .primary))
      let index =
        calendar.dateComponents([tickUnit], from: origin, to: date).value(for: tickUnit) ?? 0
      guard index.isMultiple(of: stride) else { return }
      context.draw(
        label,
        at: CGPoint(x: x + width / 2, y: header * 0.75))
    }
    guard drag == nil else { return }
    let first = day(origin, max(0, Int((offset.x - names) / scale)))
    let last = day(origin, max(0, Int((offset.x + size.width - names - 1) / scale)))
    let title =
      calendar.isDate(first, equalTo: last, toGranularity: .month)
      ? first.formatted(.dateTime.month(.wide).year().locale(locale))
      : (first..<last).formatted(.interval.month(.abbreviated).year().locale(locale))
    for candidate in [
      title, first.formatted(.dateTime.month(.abbreviated).year().locale(locale)),
      first.formatted(.dateTime.month(.abbreviated).locale(locale)),
    ] {
      let text = Text(candidate.prefix(1).uppercased() + candidate.dropFirst()).font(
        dateFont.weight(.semibold))
      let resolved = context.resolve(text)
      if resolved.measure(in: CGSize(width: 1000, height: header)).width <= size.width - left - 4 {
        context.draw(resolved, at: CGPoint(x: (left + size.width) / 2, y: 17))
        break
      }
    }
  }
}
