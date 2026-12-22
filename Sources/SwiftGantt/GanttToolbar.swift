import SwiftUI

extension GanttSurface {
  // Button zoom preserves the leading edges when the plan is already at its origin.
  private func setZoom(_ value: CGFloat, viewport: CGSize) {
    let anchor = UnitPoint(x: view.offset.x == 0 ? 0 : 0.5, y: view.offset.y == 0 ? 0 : 0.5)
    zoomTable(value, from: (view.tableZoom, view.offset), anchor: anchor, viewport: viewport)
  }

  @ToolbarContentBuilder
  func controls(_ viewport: CGSize) -> some ToolbarContent {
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
            Text(daysOnly ? "Days" : "\(Int((view.tableZoom * 100).rounded()))%")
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
        view.changeSpacing(factor, viewport: viewport, lastDate: lastDate)
      } else {
        setZoom(view.tableZoom * factor, viewport: viewport)
      }
    } label: {
      Image(systemName: icon).frame(width: 42, height: 44).contentShape(.rect)
    }.accessibilityLabel(title)
      .disabled(!daysOnly && (factor < 1 ? view.tableZoom <= 0.65 : view.tableZoom >= 3))
  }

}
