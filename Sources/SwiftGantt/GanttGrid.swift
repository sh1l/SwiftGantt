import SwiftUI

extension GanttSurface {
  func table(_ list: [GanttRow], size: CGSize, inset: CGFloat, bottomInset: CGFloat)
    -> some View
  {
    let available = CGSize(width: size.width, height: max(0, size.height - bottomInset))
    let names = view.nameWidth
    let layout = FoldLayout(
      list, folding?.id, folding?.fraction ?? 1, height, view.header - view.offset.y)
    let range = view.renderedRows(
      count: list.count, height: height, inset: inset,
      viewportHeight: size.height, foldingCount: layout.children.count)
    let moving = interaction.reordering
    let drop = moving?.drop(in: list, layout: view, height: height)
    let top = range.lowerBound
    let last = range.upperBound
    return ZStack(alignment: .topLeading) {
      Color(.systemBackground)
      Canvas { context, _ in
        let bottom = min(size.height, layout.edge(list.count))
        context.clip(
          to: Path(
            CGRect(x: 0, y: view.header, width: size.width, height: max(0, bottom - view.header))))

        drawCalendar(&context, size, names)
        if moving == nil { drawLinks(&context, list, size, layout) }
      }.allowsHitTesting(false)
      ForEach(range, id: \.self) { i in
        let row = list[i]
        let fraction = layout.factor(i)
        let slot = moving?.shiftedIndex(i, drop: drop) ?? i
        taskRow(row, size: size, available: available)
          .frame(height: height * fraction)
          .clipped()
          .opacity(moving?.id == row.id ? 0 : min(1, fraction * 1.6))
          .allowsHitTesting(moving == nil && fraction == 1)
          .offset(y: layout.edge(slot))
          .animation(reduced || moving == nil ? nil : .easeOut(duration: 0.15), value: slot)
      }
      Canvas { context, _ in
        // A single pixel-aligned layer spans both columns, including section boundaries.
        let bottom = min(size.height, layout.edge(list.count))
        let pixel = 1 / (displayScale * view.tableZoom)
        let ink = GraphicsContext.Shading.color(.primary.opacity(0.20))
        for i in top...max(top, last) {
          let y = layout.edge(i)
          if y > view.header && (i == 0 || layout.factor(i - 1) * height > 1) {
            context.fill(
              Path(
                CGRect(
                  x: 0, y: (y * displayScale).rounded() / displayScale,
                  width: size.width, height: pixel)), with: ink)
          }
        }
        let x = ((names - view.offset.x) * displayScale).rounded() / displayScale
        if x > 0 {
          for column in [x - dateColumn, x] {
            context.fill(
              Path(
                CGRect(
                  x: column, y: view.header, width: pixel, height: max(0, bottom - view.header))),
              with: ink)
          }
        }
      }.allowsHitTesting(false)
      if let moving, list.indices.contains(moving.source), list[moving.source].id == moving.id {
        // Draw a second instance so the lifted row survives scrolling past its original slot.
        taskRow(list[moving.source], size: size, available: available)
          .clipped()
          .modifier(LiftedRowStyle())
          .offset(y: moving.top(in: view, height: height, available: available.height))
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
      // Keep taps off rows passing behind the header while preserving scroll gestures.
      Color.clear.frame(height: view.header).contentShape(.rect)
    }
    .frame(width: size.width, height: size.height, alignment: .topLeading)
    .contentShape(.rect)
    .accessibilityElement(children: .contain)
    .sensoryFeedback(.selection, trigger: interaction.drag?.delta)
    .onChange(of: showNames) { interaction.selectedBar = nil }
  }

  private func taskRow(_ row: GanttRow, size: CGSize, available: CGSize) -> some View {
    let names = view.nameWidth
    let rect = bar(row, height / 2)
    return ZStack(alignment: .topLeading) {
      if let rect {
        marker(row, rect, available)
      } else if view.columnFraction < 1 {
        Button {
          onSelect(row.id)
        } label: {
          Label(row.name + " · Set dates", systemImage: "calendar.badge.plus")
            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1).padding(.horizontal)
            .frame(width: size.width, height: 44, alignment: .leading)
        }.offset(x: names - view.offset.x, y: height / 2 - 22).opacity(1 - view.columnFraction)
      }
      if view.offset.x < names {
        nameCell(row, view.columnWidth, available).offset(
          x: names - view.columnWidth - view.offset.x)
      }
      if canEdit(row), interaction.selectedBar == row.id, let rect {
        handles(rect)
      }
    }
    .frame(width: size.width, height: height, alignment: .topLeading)
  }

  private func drawLinks(
    _ context: inout GraphicsContext, _ list: [GanttRow], _ size: CGSize, _ layout: FoldLayout
  ) {
    for (j, i) in schedule.links {
      let row = list[i]
      let predecessor = list[j].id
      guard let source = bar(list[j], layout.mid(j)),
        let target = bar(row, layout.mid(i))
      else { continue }
      guard max(source.maxY, target.maxY) >= view.header - height,
        min(source.minY, target.minY) <= size.height + height
      else { continue }
      var context = context
      context.opacity *= min(layout.factor(i), layout.factor(j))
      let between = (min(i, j) + 1)..<max(i, j)
      let obstacles = between.compactMap { k in
        layout.factor(k) > 0 ? bar(list[k], layout.mid(k)) : nil
      }
      let route = DependencyRoute(
        source: source, target: target, obstacles: obstacles,
        entryY: layout.edge(i > j ? i : i + 1))
      let highlighted = interaction.selectedBar == row.id || interaction.selectedBar == predecessor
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

}

private struct LiftedRowStyle: ViewModifier {
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    if #available(iOS 26, *) {
      content.glassEffect(.regular, in: shape)
    } else {
      content.background(.regularMaterial, in: shape)
        .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
    }
  }
}
