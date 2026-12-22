import SwiftUI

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
  private var reorder: ((String, GanttTaskPlacement) -> Void)?
  @State private var folded: Set<String> = []

  /// Enable vertical dragging by task name. Apply the placement in your data source.
  public func onTaskReorder(_ action: @escaping (String, GanttTaskPlacement) -> Void) -> Self {
    var chart = self
    chart.reorder = action
    return chart
  }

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
  }

  public var body: some View {
    GanttSurface(
      rows: rows, firstDate: firstDate, lastDate: lastDate, focus: $focus,
      showNames: showNames, showsToolbar: showsToolbar, onSelect: onSelect,
      onNewEvent: onNewEvent, onMove: onMove, reorder: reorder, folded: $folded,
      schedule: GanttLayout(rows, folded: folded))
  }
}

struct GanttSurface: View {
  let rows: [GanttRow]
  let firstDate: Date?
  let lastDate: Date?
  @Binding var focus: Date?
  let showNames: Bool
  let showsToolbar: Bool
  let onSelect: (String) -> Void
  let onNewEvent: ((Date) -> Void)?
  let onMove: ((String, ClosedRange<Date>) -> Void)?
  @Environment(\.locale) var locale
  let reorder: ((String, GanttTaskPlacement) -> Void)?
  @Binding var folded: Set<String>
  let schedule: GanttLayout
  @State var view = GanttViewport()
  @State var interaction = GanttInteraction()
  @State var initialized = false
  @State var daysOnly = false
  func canEdit(_ row: GanttRow) -> Bool {
    onMove != nil && !row.group && !row.point && row.range != nil
  }

  @Environment(\.accessibilityReduceMotion) var reduced
  @Environment(\.displayScale) var displayScale
  @State var folding: (id: String, fraction: CGFloat, closing: Bool)?
  @State private var foldMotion = ChartMotion()
  @State private var columnMotion = ChartMotion()
  @State private var edgeScroll = ChartMotion()
  @State private var snapMotion = ChartMotion()
  @ScaledMetric(relativeTo: .subheadline) var height: CGFloat = 54
  let dateColumn: CGFloat = 62

  var visible: [GanttRow] { schedule.rows }

  func fit(_ size: CGSize) {
    edgeScroll.stop()
    interaction.reordering = nil
    columnMotion.stop()
    view.fit(size, firstDate: firstDate, lastDate: lastDate, showNames: showNames)
  }

  func move(to date: Date, size: CGSize) {
    view.move(to: date, size: size, lastDate: lastDate)
  }

  func zoomTable(
    _ factor: CGFloat, from initial: (zoom: CGFloat, offset: CGPoint),
    anchor: UnitPoint, viewport: CGSize
  ) {
    view.zoomTable(
      factor, from: initial, anchor: CGPoint(x: anchor.x, y: anchor.y),
      viewport: viewport, rowCount: visible.count, height: height, lastDate: lastDate)
  }
  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let inset = proxy.safeAreaInsets.top
      // Draw through the bottom safe area but keep the last row reachable above the toolbar.
      let viewport = CGSize(width: size.width, height: size.height + proxy.safeAreaInsets.bottom)
      let content = CGSize(
        width: size.width / view.tableZoom, height: viewport.height / view.tableZoom)
      let list = visible
      let extent = CGSize(
        width: size.width + view.scrollLimit(content, scale: view.scale, lastDate: lastDate)
          * view.tableZoom,
        height: inset
          + max(size.height, (view.header + CGFloat(list.count) * height) * view.tableZoom)
          + proxy.safeAreaInsets.bottom)
      let gridFrame = proxy.frame(in: .global)
        .divided(
          atDistance: (view.header + CGFloat(list.count) * height) * view.tableZoom, from: .minYEdge
        )
        .slice

      TimelineScroll(
        offset: $view.offset, topInset: inset, zoom: view.tableZoom, extent: extent,
        resizing: { edit(at: $0, in: list, resize: true) != nil },
        begin: { point, resize in
          snapMotion.stop()
          interaction.settling = nil
          if !resize, reorder != nil, folding == nil, interaction.pinch == nil,
            point.x >= 0, point.x < view.nameWidth - view.offset.x,
            let i = view.row(at: point.y, height: height), list.indices.contains(i),
            case .task = list[i].kind
          {
            interaction.selectedBar = nil
            interaction.reordering = TaskReorder(
              source: i, id: list[i].id, y: point.y,
              grabOffset: point.y - view.centerY(i, height: height))
            startEdgeScroll(size)
            return true
          }
          interaction.drag = edit(at: point, in: list, resize: resize)
          interaction.selectedBar = interaction.drag?.row.id
          return interaction.drag != nil
        },
        change: { dx, y in
          if interaction.reordering != nil {
            interaction.reordering?.y = y
          } else {
            interaction.drag?.update(dx: dx, in: view)
          }
        },
        finish: { point, cancelled in
          defer {
            edgeScroll.stop()
            interaction.reordering = nil
            interaction.editEnded = .now
            interaction.drag = nil
          }
          guard !cancelled, interaction.pinch == nil else { return }
          if let moving = interaction.reordering {
            if let drop = moving.drop(in: list, layout: view, height: height) {
              reorder?(moving.id, drop.placement)
            }
          } else if let drag = interaction.drag, let range = span(drag.row) {
            if range != drag.row.range { onMove?(drag.row.id, range) }
            settle(drag)
          } else if let point {
            createEvent(at: point, in: list)
          }
        },
        scroll: { interaction.selectedBar = nil },
        magnify: { factor, anchor in
          guard let factor else {
            interaction.pinch = nil
            return
          }
          interaction.drag = nil
          interaction.reordering = nil
          if interaction.pinch == nil { interaction.pinch = (view.tableZoom, view.offset) }
          if let pinch = interaction.pinch {
            zoomTable(pinch.zoom * factor, from: pinch, anchor: anchor, viewport: viewport)
          }
        },
        visibleFrame: gridFrame,
        chart: table(
          list, size: content, inset: inset,
          bottomInset: proxy.safeAreaInsets.bottom / view.tableZoom
        )
        .scaleEffect(view.tableZoom, anchor: .topLeading)
        .frame(width: size.width, height: viewport.height, alignment: .topLeading)
        .padding(.top, inset)
        .clipped()
      )
      .frame(width: size.width, height: viewport.height + inset)
      .padding(.top, -inset)
      .modifier(
        CalendarBar(labels: navigationHeader(content), height: view.header * view.tableZoom)
      )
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
        edgeScroll.stop()
        snapMotion.stop()
        interaction = GanttInteraction()
        foldMotion.stop()
        columnMotion.stop()
        finishFold()
        view.columnFraction = showNames ? 1 : 0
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
        interaction.reordering = nil
        if let active = interaction.drag, !rows.contains(active.row) { interaction.drag = nil }
        if old.compactMap(\.start).isEmpty { fit(size) }
        if let first = firstDate, view.days(view.origin, first) < 0 {
          view.origin = view.calendar.startOfDay(for: first)
          view.offset.x = 0
        }
        view.offset.x = min(
          view.offset.x, view.scrollLimit(content, scale: view.scale, lastDate: lastDate))
        view.offset.y = min(
          view.offset.y,
          max(0, CGFloat(list.count) * height + view.header - size.height / view.tableZoom))
      }
    }
  }

  private func settle(_ drag: Drag) {
    let remainder = CGFloat(drag.delta) - drag.displacement
    guard !reduced, abs(remainder * view.scale * view.tableZoom) > 0.5 else { return }
    interaction.settling = drag
    snapMotion.animate(reduced: reduced, duration: 0.12) { progress in
      if progress == 1 {
        interaction.settling = nil
      } else {
        interaction.settling?.displacement = drag.displacement + remainder * progress
      }
    }
  }

  private func startEdgeScroll(_ size: CGSize) {
    var lastTime = CACurrentMediaTime()
    edgeScroll.start { now in
      guard let moving = interaction.reordering else { return false }
      let available = size.height / view.tableZoom
      let speed = moving.scrollSpeed(in: view, available: available)
      let limit = max(0, view.header + CGFloat(visible.count) * height - available)
      let next = min(limit, max(0, view.offset.y + speed * min(0.05, now - lastTime)))
      if view.offset.y != next { view.offset.y = next }
      lastTime = now
      return true
    }
  }

  func openness(_ row: GanttRow) -> CGFloat {
    if let folding, folding.id == row.id { return folding.fraction }
    return folded.contains(row.id) ? 0 : 1
  }

  private func finishFold() {
    if let folding, folding.closing { folded.insert(folding.id) }
    folding = nil
  }

  func toggleGroup(_ row: GanttRow, _ size: CGSize) {
    foldMotion.stop()
    if folding?.id != row.id { finishFold() }
    let from = openness(row)
    let closing = folding.map { !$0.closing } ?? !folded.contains(row.id)
    folded.remove(row.id)
    let list = rows.visibleRows(folded: folded)
    let layout = FoldLayout(list, row.id, closing ? 0 : 1, height, view.header)
    let startY = view.offset.y
    let endY = min(startY, max(0, layout.edge(list.count) - size.height))
    folding = (row.id, from, closing)
    foldMotion.animate(reduced: reduced) { t in
      view.offset.y = startY + (endY - startY) * t
      folding = (row.id, from + ((closing ? 0 : 1) - from) * t, closing)
      if t == 1 { finishFold() }
    }
  }

  private func slideColumn(_ size: CGSize) {
    columnMotion.stop()
    let from = view.columnFraction
    let to: CGFloat = showNames ? 1 : 0
    let startScale = view.scale
    let endScale = min(
      120,
      startScale * (size.width - view.columnWidth * to)
        / max(1, size.width - view.columnWidth * from))
    let startX = view.offset.x
    columnMotion.animate(reduced: reduced) { t in
      view.columnFraction = from + (to - from) * t
      view.scale = startScale + (endScale - startScale) * t
      view.offset.x = startX * (1 - t)
    }
  }

}
