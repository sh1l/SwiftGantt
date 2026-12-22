import Foundation

/// A row in display order. Place children directly after their group.
public struct GanttRow: Identifiable, Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    case task(ClosedRange<Date>?)
    case group(ClosedRange<Date>)
    case milestone(Date)
  }

  public let id: String
  public let name: String
  public var kind: Kind
  public let depth: Int
  public let completion: Double
  public let predecessor: String?

  /// Both endpoints are included. Completion is a fraction between zero and one.
  public init(
    id: String, name: String, kind: Kind, depth: Int = 0,
    completion: Double = 0, predecessor: String? = nil
  ) {
    self.id = id
    self.name = name
    self.kind = kind
    self.depth = max(0, depth)
    self.completion = completion.isFinite ? min(1, max(0, completion)) : 0
    self.predecessor = predecessor == id ? nil : predecessor
  }

  public var range: ClosedRange<Date>? {
    switch kind {
    case .task(let range): range
    case .group(let range): range
    case .milestone(let date): date...date
    }
  }

  var start: Date? { range?.lowerBound }
  var end: Date? { range?.upperBound }
  var group: Bool {
    if case .group = kind { return true }
    return false
  }
  var point: Bool {
    if case .milestone = kind { return true }
    return false
  }
  var progress: String { completion.formatted(.percent.precision(.fractionLength(0))) }
}

extension Array where Element == GanttRow {
  func visibleRows(folded: Set<String>) -> Self {
    guard !folded.isEmpty else { return self }
    var limit = Int.max
    return filter { row in
      guard row.depth <= limit else { return false }
      limit = row.group && folded.contains(row.id) ? row.depth : Int.max
      return true
    }
  }
}

extension GanttRow {
  enum Edit { case move, start, end }

  func editedRange(_ edit: Edit, days: Int, calendar: Calendar) -> ClosedRange<Date>? {
    guard case .task(let interval?) = kind, days != 0 else { return range }
    let start = interval.lowerBound
    let end = interval.upperBound
    func shift(_ date: Date) -> Date {
      calendar.date(byAdding: .day, value: days, to: date) ?? date
    }
    switch edit {
    case .start: return min(shift(start), end)...end
    case .end: return start...max(start, shift(end))
    case .move:
      let moved = shift(start)
      return moved...max(moved, shift(end))
    }
  }
}
