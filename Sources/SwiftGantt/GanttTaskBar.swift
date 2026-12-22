import SwiftUI

// Adaptation of SVAR Gantt (apps/widget/src/themes/Willow.svelte,
// components/chart/Bars.svelte and Links.svelte). MIT, see SVAR-LICENSE.txt.
// https://github.com/svar-widgets/gantt
enum Willow {
  static let task = Color(red: 57 / 255, green: 131 / 255, blue: 235 / 255)
  static let taskFill = Color(red: 31 / 255, green: 107 / 255, blue: 217 / 255)
  static let summary = Color(red: 0, green: 186 / 255, blue: 148 / 255)
  static let summaryFill = Color(red: 9 / 255, green: 159 / 255, blue: 129 / 255)
  static let milestone = Color(red: 173 / 255, green: 68 / 255, blue: 171 / 255)
  static let link = Color.secondary
}

extension GanttSurface {
  func nameCell(_ row: GanttRow, _ width: CGFloat, _ size: CGSize) -> some View {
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
        guard interaction.allowsTap else { return }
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
      }.accessibilityIdentifier("ganttName-" + row.name)
    }.buttonStyle(.plain).frame(width: width, height: height)
  }

  @ViewBuilder func marker(_ row: GanttRow, _ rect: CGRect, _ size: CGSize) -> some View {
    let color = row.group ? Willow.summary : Willow.task
    // Fade out the old label before showing the other alignment.
    let inlineOpacity = max(0, view.columnFraction * 2 - 1)
    let timelineOpacity = max(0, 1 - view.columnFraction * 2)
    // Choose placement in document coordinates. Clipping the viewport must
    // never make a label jump to the opposite end of its bar.
    let textWidth = ceil(
      (row.name as NSString).size(withAttributes: [
        .font: UIFont.preferredFont(forTextStyle: .subheadline)
      ]).width)
    let required = textWidth + (row.group ? 70 : 18)
    let inside = !row.point && rect.width >= required
    let availableBefore = rect.minX + view.offset.x - view.nameWidth
    let layoutWidth = size.width * view.tableZoom
    let before =
      availableBefore > layoutWidth - (rect.maxX + view.offset.x) && availableBefore > required + 16
    let gap: CGFloat = before && row.predecessor != nil ? 18 : 11
    let labelWidth = inside ? rect.width : min(required + 8, max(0, layoutWidth - 24))
    let center =
      inside
      ? rect.midX : before ? rect.minX - labelWidth / 2 - gap : rect.maxX + labelWidth / 2 + gap

    Button {
      guard interaction.allowsTap else { return }
      if canEdit(row) && interaction.selectedBar != row.id {
        interaction.selectedBar = row.id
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
            if view.columnFraction > 0 && row.group && rect.width >= 44 {
              Text(row.progress).font(.footnote.bold()).lineLimit(1).foregroundStyle(.white)
                .opacity(inlineOpacity)
            } else if view.columnFraction > 0 && inside {
              Text(row.name).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                .padding(.horizontal, 6).lineLimit(1).opacity(inlineOpacity)
            }
          }
        }
      }.frame(width: rect.width, height: 44)
        .contentShape(Rectangle().inset(by: -max(0, (32 / view.tableZoom - rect.width) / 2)))
    }.buttonStyle(.plain)
      .accessibilityLabel(row.name)
      .accessibilityHint(canEdit(row) ? "Tap to resize or hold to move. Tap again to open." : "")
      .accessibilityIdentifier("ganttBar-" + row.name)
      .position(x: rect.midX, y: rect.midY)

    if view.columnFraction < 1 {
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
        .opacity(interaction.selectedBar == row.id && !inside ? 0 : timelineOpacity)
        .allowsHitTesting(!inside && !showNames)
        .accessibilityHidden(true)
        .position(x: center, y: rect.midY)
    }
  }

  @ViewBuilder func handles(_ rect: CGRect) -> some View {
    ForEach([-1, 1], id: \.self) { side in
      let edge = side < 0 ? rect.minX : rect.maxX
      let x = edge + CGFloat(side) * 8 / view.tableZoom
      Capsule()
        .fill(Willow.taskFill)
        .frame(width: 4 / view.tableZoom, height: min(24 / view.tableZoom, 28))
        .background {
          Capsule().fill(Color(.systemBackground)).padding(-1.5 / view.tableZoom)
        }
        .position(x: x, y: rect.midY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
  }

}
