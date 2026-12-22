# SwiftGantt

Interactive Gantt charts for SwiftUI on iOS 17 and later. Display groups, milestones, progress and dependencies. Drag a task to reschedule it or pull a handle to change its duration. The bar follows your finger and snaps to the nearest day on release.

<p align="center">
  <img src="Media/schedule.png" width="30%" alt="App release schedule with tasks grouped by phase">
  <img src="Media/timeline.png" width="30%" alt="Full-width timeline with the task columns hidden">
  <img src="Media/navigation.png" width="30%" alt="Pinned dates and navigation title while scrolling">
</p>

[Watch the timeline demo (MP4)](https://github.com/sh1l/SwiftGantt/releases/download/0.2.1/SwiftGantt.mp4) · [Watch row reordering (MP4)](https://github.com/sh1l/SwiftGantt/releases/download/0.2.1/TaskReorder.mp4) · [Browse the example](Example/App/Demo.swift)

## Installation

SwiftGantt requires iOS 17 or later and Xcode 26 or later. It uses SwiftUI and UIKit with no third-party package dependencies.

In Xcode, choose **File → Add Package Dependencies**, paste the URL below, and add the **SwiftGantt** product to your iOS target.

```text
https://github.com/sh1l/SwiftGantt.git
```

For a Swift package, add this entry to the package dependencies in `Package.swift`.

```swift
.package(url: "https://github.com/sh1l/SwiftGantt.git", .upToNextMinor(from: "0.2.1"))
```

Add the product to the dependencies of your iOS target.

```swift
.product(name: "SwiftGantt", package: "SwiftGantt")
```

## Quick start

The app owns the schedule. Updating the matching row in `onMove` commits a drag or resize.

```swift
import SwiftUI
import SwiftGantt

struct Schedule: View {
  private static func sample() -> [GanttRow] {
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: .now)
    let finish = calendar.date(byAdding: .day, value: 2, to: today) ?? today
    let launch = calendar.date(byAdding: .day, value: 1, to: finish) ?? finish
    return [
      GanttRow(id: "build", name: "Build", kind: .task(today...finish), completion: 0.5),
      GanttRow(id: "ship", name: "Ship", kind: .milestone(launch), predecessor: "build")
    ]
  }

  @State private var rows = Schedule.sample()

  var body: some View {
    NavigationStack {
      GanttChart(rows: rows, onMove: { id, dates in
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        rows[index].kind = .task(dates)
      })
      .navigationTitle("Schedule")
      .navigationBarTitleDisplayMode(.inline)
    }
  }
}
```

## Reading dependencies

In the Design group, **Research → Prototype** means that Prototype depends on Research. Follow the line from the right edge of Research to the arrowhead at the left edge of Prototype. The line goes around User flows and Wireframes. Neither is part of that link. Tap either connected task bar to highlight the arrow.

## Try it

Clone this repository and open [GanttDemo.xcodeproj](Example/GanttDemo.xcodeproj) in Xcode 26 or newer. Select **GanttDemo**, choose an iPhone simulator and press **Run**. The project links the local package. XcodeGen is optional.

| Action | Gesture |
| --- | --- |
| Edit dates or progress | Tap a task name |
| Reorder tasks | Hold the task name on the left and drag the entire row up or down. Pause near the top or bottom to scroll |
| Reschedule a task | Hold the blue bar and drag horizontally |
| Resize | Tap a bar, then drag a handle |
| Create a task | Hold an empty date cell or tap the top plus button |
| Collapse or expand | Tap the triangle beside a group |
| Show the full timeline | Tap the sidebar button |
| Zoom | Pinch or use the bottom controls. Tap the percentage to switch to day width |
| Reset the view | Tap **Fit** |

The demo follows a mobile app from design through rollout. Editor controls and gesture help are in Ukrainian. It keeps changes in memory until you restart it.

## Reordering tasks

[Watch a full row move within and between groups (MP4)](https://github.com/sh1l/SwiftGantt/releases/download/0.2.1/TaskReorder.mp4)

Attach `.onTaskReorder` directly to `GanttChart` to let people drag tasks by name. The row follows the finger, including the date and task bar. The callback receives the moved ID and a position relative to another task. Apply that change to your own data. A flat list can use the following approach.

```swift
GanttChart(rows: rows)
  .onTaskReorder { id, placement in
    guard let source = rows.firstIndex(where: { $0.id == id }) else { return }
    let anchor: String
    let after: Bool
    switch placement {
    case .before(let other): (anchor, after) = (other, false)
    case .after(let other): (anchor, after) = (other, true)
    }
    guard let target = rows.firstIndex(where: { $0.id == anchor }) else { return }
    rows.move(fromOffsets: IndexSet(integer: source), toOffset: target + (after ? 1 : 0))
  }
```

For grouped schedules, assign the moved task to the destination task's group and recompute the group summaries. See the [demo implementation](Example/App/Demo.swift). Reordering leaves dates and dependency IDs unchanged. Group headers and milestones stay fixed.

## Data and interaction

- Give each row a unique, stable string ID. The first occurrence of a duplicate ID wins.
- Task ranges include both calendar days. A single-day task uses the same date twice. Use `.task(nil)` for an unscheduled task.
- Place a group's children immediately after it with greater `depth`. The app supplies group dates and progress. The [demo](Example/App/Demo.swift) recalculates them from its tasks.
- Set `completion` from 0 to 1. Set `predecessor` to another row's ID to draw a connector. Links do not automatically reschedule tasks.
- Provide `onMove` to enable editing and commit the proposed range in your own model. Use `onSelect` to open details and `onNewEvent` to handle a long press on an empty date.
- Pass a `Binding<Date?>` to `focus` to scroll to a date. The chart clears the binding after consuming it.
- Use `showNames` to toggle the columns and `showsToolbar` to hide the built-in zoom and date controls. Host the chart in a navigation stack for the toolbar. The pinned calendar uses a system safe area bar on iOS 26+ and a material overlay on earlier versions.

## Tests

Run **Product → Test** with an iOS simulator selected. Open Package.swift for the model tests and the GanttDemo project for the UI tests. The package targets iOS and uses UIKit, so macOS-hosted `swift test` is unsupported.

## License

[MIT](LICENSE). The chart adapts parts of [SVAR Gantt](https://github.com/svar-widgets/gantt). See [SVAR-LICENSE.txt](SVAR-LICENSE.txt) for the original copyright and license.
