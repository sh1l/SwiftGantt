import SwiftGantt
import SwiftUI

private func day(_ n: Int) -> Date {
  let calendar = Calendar.current
  return calendar.date(byAdding: .day, value: n, to: calendar.startOfDay(for: .now)) ?? .now
}

private struct Item: Identifiable {
  let id = UUID().uuidString
  var name: String
  var start: Date
  var end: Date
  var predecessor: String?
  var progress: Double = 0
  var phase: String = "Backlog"
}

private func sample() -> [Item] {
  let phases = [
    ("Design", ["Research", "User flows", "Wireframes", "Prototype", "UI review"]),
    ("Development", ["API", "Sign in", "Feed", "Search", "Push alerts"]),
    ("Testing", ["Unit tests", "UI tests", "TestFlight", "Bug fixes", "Regression"]),
    ("Launch", ["App icon", "Screenshots", "App review", "Rollout", "Monitoring"]),
  ]
  var result: [Item] = []
  for (i, phase) in phases.enumerated() {
    for (j, title) in phase.1.enumerated() {
      let start = i + j
      result.append(
        Item(
          name: title, start: day(start - 2), end: day(start),
          predecessor: j == 3 ? result[result.count - 3].id : nil,
          progress: max(0, 1 - Double(start) / 3), phase: phase.0))
    }
  }
  return result
}

@main struct GanttDemo: App {
  var body: some Scene { WindowGroup { Plan() } }
}

private struct Plan: View {
  @State private var items = sample()
  @State private var editing: Item?
  @State private var help = false
  @State private var names = true
  @State private var focus: Date?

  private var rows: [GanttRow] {
    var result: [GanttRow] = []
    var seen = Set<String>()
    for phase in items.map(\.phase) where seen.insert(phase).inserted {
      let tasks = items.filter { $0.phase == phase }
      guard let start = tasks.map(\.start).min(), let end = tasks.map(\.end).max() else { continue }
      let progress = tasks.map(\.progress).reduce(0, +) / Double(tasks.count)
      result.append(
        GanttRow(id: phase, name: phase, kind: .group(start...end), completion: progress))
      for item in tasks {
        result.append(
          GanttRow(
            id: item.id, name: item.name, kind: .task(item.start...item.end),
            depth: 1, completion: item.progress,
            predecessor: item.predecessor))
      }
    }
    result.append(
      GanttRow(id: "finish", name: "Release", kind: .milestone(items.map(\.end).max() ?? day(0))))
    return result
  }

  private func reorder(_ id: String, _ placement: GanttTaskPlacement) {
    let anchor: String
    let after: Bool
    switch placement {
    case .before(let target): (anchor, after) = (target, false)
    case .after(let target): (anchor, after) = (target, true)
    }
    guard id != anchor, let source = items.firstIndex(where: { $0.id == id }),
      let target = items.firstIndex(where: { $0.id == anchor })
    else { return }
    var updated = items
    var task = updated.remove(at: source)
    task.phase = items[target].phase
    updated.insert(task, at: target - (source < target ? 1 : 0) + (after ? 1 : 0))
    items = updated
  }

  private func add(_ date: Date) {
    editing = Item(name: "", start: date, end: date)
  }

  var body: some View {
    NavigationStack {
      GanttChart(
        rows: rows, focus: $focus, showNames: names,
        onSelect: { id in
          editing = items.first { $0.id == id }
        }, onNewEvent: add,
        onMove: { id, range in
          guard let index = items.firstIndex(where: { $0.id == id }) else { return }
          items[index].start = range.lowerBound
          items[index].end = range.upperBound
        }
      )
      .onTaskReorder(reorder)
      .navigationTitle("SwiftGantt")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Жести", systemImage: "questionmark.circle") { help = true }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
          Button("Назви", systemImage: "sidebar.left") { names.toggle() }
          Button("Додати", systemImage: "plus") { add(day(0)) }
        }
      }
      .alert("Як керувати планом", isPresented: $help) {
        Button("Зрозуміло") {}
      } message: {
        Text(
          "Затисніть назву зліва й перетягніть її на нове місце або в іншу групу. Торкніться назви, щоб змінити дати й прогрес. Утримуйте синю смугу та перетягніть її. Щоб змінити тривалість, торкніться смуги й потягніть за край.\n\nУтримуйте вільну клітинку, щоб додати завдання. Зведіть або розведіть два пальці для зміни масштабу. Зміни діють до перезапуску демо."
        )
      }
      .sheet(item: $editing) { item in
        Editor(item: item) { updated in
          if let i = items.firstIndex(where: { $0.id == updated.id }) {
            items[i] = updated
          } else {
            items.insert(updated, at: 0)
          }
          focus = updated.start
        }
      }
    }
  }
}

private struct Editor: View {
  @State var item: Item
  let save: (Item) -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        TextField("Назва завдання", text: $item.name)
        DatePicker("Початок", selection: $item.start, displayedComponents: .date)
          .onChange(of: item.start) { _, date in item.end = max(date, item.end) }
        DatePicker("Кінець", selection: $item.end, in: item.start..., displayedComponents: .date)
        Section("Виконано \(item.progress.formatted(.percent))") {
          Slider(value: $item.progress, in: 0...1, step: 0.05)
        }
      }
      .navigationTitle("Завдання")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Зберегти") {
            save(item)
            dismiss()
          }
          .disabled(item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }
  }
}
