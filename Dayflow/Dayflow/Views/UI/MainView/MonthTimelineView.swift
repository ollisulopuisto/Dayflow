import AppKit
import SwiftUI

/// Per-day totals shown in one cell of the month grid.
struct MonthDaySummary: Equatable {
  var totalSeconds: TimeInterval = 0
  /// Seconds per category filter key, plus the display name for colour lookup.
  var secondsByCategory: [String: TimeInterval] = [:]
  var matchingSecondsByCategory: [String: TimeInterval] = [:]
  var firstMatchingIDByCategory: [String: String] = [:]

  /// Seconds of this day that match the search, across categories.
  var matchingSeconds: TimeInterval {
    matchingSecondsByCategory.values.reduce(0, +)
  }
}

/// What the month view may say about a search. Results are tied to the month and
/// terms they were computed for, so a stale load never shows as the current one.
enum MonthSearchDisplay: Equatable {
  case inactive
  case loading
  case noMatches
  case matches(MonthSearchResult)

  init(
    currentTerms: [String], currentRange: TimelineMonthRange,
    loadedTerms: [String]?, loadedRange: TimelineMonthRange?,
    summaries: [String: MonthDaySummary]
  ) {
    guard !currentTerms.isEmpty else {
      self = .inactive
      return
    }
    guard loadedTerms == currentTerms, loadedRange == currentRange else {
      self = .loading
      return
    }
    let result = MonthSearchResult(summaries)
    self = result.matchingDays > 0 ? .matches(result) : .noMatches
  }

  var isSearching: Bool { self != .inactive }

  /// Day highlights and bar dimming only follow results for the current query.
  var showsResults: Bool {
    switch self {
    case .noMatches, .matches: return true
    case .inactive, .loading: return false
    }
  }
}

/// What the month header says about a search: how many days match and for how long.
struct MonthSearchResult: Equatable {
  var matchingDays: Int
  var matchingSeconds: TimeInterval

  init(_ summaries: [String: MonthDaySummary]) {
    let matching = summaries.values.filter { $0.matchingSeconds > 0 }
    matchingDays = matching.count
    matchingSeconds = matching.reduce(0) { $0 + $1.matchingSeconds }
  }
}

enum MonthTimelineSummary {
  /// True when the whole calendar day starts after `now`, so it cannot have activity yet.
  static func isFutureDay(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> Bool {
    calendar.startOfDay(for: date) > now
  }

  /// Groups activities by their 4 AM-bounded day string and sums time per category.
  /// Idle time is left out of the totals.
  ///
  /// Activities are split across every 4 AM→4 AM day window they overlap, and
  /// overlapping coverage within a day is counted once.
  static func summarize(
    _ activities: [TimelineActivity],
    mutedCategoryKeys: Set<String> = [],
    idleCategoryKeys: Set<String> = [],
    searchTerms: [String] = []
  ) -> [String: MonthDaySummary] {
    var activityByDay: [String: [(start: Int, end: Int, key: String, matches: Bool, id: String, originalStart: Date)]] = [:]
    for activity in activities {
      let key = categoryFilterKey(activity.category)
      if idleCategoryKeys.contains(key) || mutedCategoryKeys.contains(key) { continue }
      let matches = !searchTerms.isEmpty && TimelineSearch.matches(terms: searchTerms, activity: activity)

      var cursor = activity.startTime
      while cursor < activity.endTime {
        let dayInfo = cursor.getDayInfoFor4AMBoundary()
        let pieceEnd = min(activity.endTime, dayInfo.endOfDay)
        guard pieceEnd > cursor else { break }
        activityByDay[dayInfo.dayString, default: []].append((
          start: Int(cursor.timeIntervalSince(dayInfo.startOfDay)),
          end: Int(pieceEnd.timeIntervalSince(dayInfo.startOfDay)),
          key: key, matches: matches, id: activity.id, originalStart: activity.startTime
        ))
        cursor = pieceEnd
      }
    }

    var result: [String: MonthDaySummary] = [:]
    for (day, dayActivities) in activityByDay {
      var summary = MonthDaySummary()
      // Assign each covered slice to one category only. Earlier-starting cards
      // take precedence; category key breaks ties deterministically.
      var clipped = dayActivities
      clipped.sort { lhs, rhs in
        if lhs.start != rhs.start {
          return lhs.start < rhs.start
        }
        if lhs.key != rhs.key { return lhs.key < rhs.key }
        if lhs.originalStart != rhs.originalStart { return lhs.originalStart < rhs.originalStart }
        return lhs.id < rhs.id
      }
      var covered: [(start: Int, end: Int)] = []
      var assigned: [(start: Int, end: Int, key: String)] = []
      for item in clipped {
        if item.matches, summary.firstMatchingIDByCategory[item.key] == nil {
          summary.firstMatchingIDByCategory[item.key] = item.id
        }
        var cursor = item.start
        var newlyAssigned = 0.0
        for interval in covered where interval.end > cursor {
          if interval.start > cursor {
            let seconds = Double(min(interval.start, item.end) - cursor)
            assigned.append((cursor, min(interval.start, item.end), item.key))
            summary.secondsByCategory[item.key, default: 0] += seconds
            newlyAssigned += seconds
            cursor = min(interval.start, item.end)
          }
          cursor = max(cursor, interval.end)
          if cursor >= item.end { break }
        }
        if cursor < item.end {
          let seconds = Double(item.end - cursor)
          assigned.append((cursor, item.end, item.key))
          summary.secondsByCategory[item.key, default: 0] += seconds
          newlyAssigned += seconds
        }
        summary.totalSeconds += newlyAssigned
        covered.append((item.start, item.end))
        covered.sort { $0.start < $1.start }
        var merged: [(start: Int, end: Int)] = []
        for interval in covered {
          if let last = merged.indices.last, interval.start <= merged[last].end {
            merged[last].end = max(merged[last].end, interval.end)
          } else {
            merged.append(interval)
          }
        }
        covered = merged
      }
      // Intersect the unchanged category coverage with matching intervals. A
      // later matching card may overlap an earlier nonmatch in the same category;
      // it must still light up that coverage, without double-counting it.
      for slice in assigned {
        var cursor = slice.start
        for match in clipped where match.matches && match.key == slice.key {
          let start = max(cursor, match.start)
          let end = min(slice.end, match.end)
          if end > start {
            summary.matchingSecondsByCategory[slice.key, default: 0] += Double(end - start)
            cursor = end
          }
        }
      }
      result[day] = summary
    }
    return result
  }
}

struct MonthTimelineView: View {
  let selectedDate: Date
  let refreshTrigger: Int
  @Binding var hasAnyActivities: Bool
  var mutedCategoryKeys: Set<String> = []
  // Search annotates the existing bars without changing their geometry or totals.
  var searchQuery: String = ""
  let onSelectDay: (Date) -> Void
  var onSelectMatch: (Date, TimelineActivity) -> Void = { _, _ in }

  @EnvironmentObject private var categoryStore: CategoryStore
  @Environment(\.dayflowTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Bumped once a search settles, so the matching days pulse once.
  @State private var searchFlash = 0
  @State private var flashedTerms: [String] = []
  /// The month and search terms the current `summaries` were computed for.
  @State private var loadedTerms: [String]?
  @State private var loadedRange: TimelineMonthRange?
  @State private var summaries: [String: MonthDaySummary] = [:]
  @State private var activitiesByID: [String: TimelineActivity] = [:]
  @State private var loadGeneration = 0
  @State private var loadTask: Task<Void, Never>?

  private static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .autoupdatingCurrent
    calendar.firstWeekday = 2
    return calendar
  }()

  private var monthRange: TimelineMonthRange {
    TimelineMonthRange.containing(selectedDate)
  }

  /// First day of the month as a plain calendar date (midnight).
  private var firstDay: Date {
    let cal = Self.calendar
    return cal.date(from: cal.dateComponents([.year, .month], from: monthRange.monthStart))
      ?? monthRange.monthStart
  }

  private var dayCount: Int {
    Self.calendar.range(of: .day, in: .month, for: firstDay)?.count ?? 30
  }

  /// Leading empty cells so the first day lands on the right weekday (Monday first).
  private var leadingBlanks: Int {
    let weekday = Self.calendar.component(.weekday, from: firstDay)
    return (weekday - Self.calendar.firstWeekday + 7) % 7
  }

  private var weekdayLabels: [String] {
    let symbols = Self.calendar.shortWeekdaySymbols
    let first = Self.calendar.firstWeekday - 1
    return (0..<7).map { symbols[(first + $0) % 7] }
  }

  private var idleKeys: Set<String> {
    Set(categoryStore.categories.filter(\.isIdle).map { categoryFilterKey($0.name) })
  }

  private var searchDisplay: MonthSearchDisplay {
    MonthSearchDisplay(
      currentTerms: TimelineSearch.terms(searchQuery), currentRange: monthRange,
      loadedTerms: loadedTerms, loadedRange: loadedRange, summaries: summaries)
  }

  var body: some View {
    let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    VStack(spacing: 6) {
      if searchDisplay.isSearching {
        searchStatus(searchDisplay)
      }
      HStack(spacing: 6) {
        ForEach(weekdayLabels, id: \.self) { label in
          Text(label)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(theme.textSecondary)
            .frame(maxWidth: .infinity)
        }
      }
      LazyVGrid(columns: columns, spacing: 6) {
        // Keep blank leading slots and day cells in one uniquely identified
        // sequence. Separate ForEach blocks can confuse LazyVGrid's child
        // identity when the number of leading blanks changes between months,
        // causing the first dates to disappear after navigating months.
        ForEach(0..<(leadingBlanks + max(dayCount, 1)), id: \.self) { slot in
          if slot < leadingBlanks {
            Color.clear.frame(height: 76)
          } else {
            dayCell(slot - leadingBlanks + 1)
          }
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 24)
    .padding(.top, 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .onAppear { load() }
    .onChange(of: monthRange) { load() }
    .onChange(of: refreshTrigger) { load() }
    .onChange(of: mutedCategoryKeys) { load() }
    .onChange(of: searchQuery) { load() }
    // New cards arrive while the view is open, so refresh like the day and week views do.
    .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
      if AppVisibility.isMainWindowOnScreen { load() }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
      _ in load()
    }
    .onDisappear { loadTask?.cancel() }
  }

  /// "Matching days: 5 · 3h 12m", that nothing matched, or that results are on their way.
  private func searchStatus(_ display: MonthSearchDisplay) -> some View {
    let found: Bool
    if case .matches = display { found = true } else { found = false }
    return HStack(spacing: 6) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 11, weight: .semibold))
      switch display {
      case .matches(let result):
        Text(
          "Matching days: \(result.matchingDays) · \(Self.durationText(result.matchingSeconds))")
      case .noMatches:
        Text("No matches this month")
      case .loading, .inactive:
        Text("Searching…")
      }
      Spacer(minLength: 0)
    }
    .font(.system(size: 12, weight: .medium))
    .foregroundColor(found ? theme.accent : theme.textSecondary)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.updatesFrequently)
  }

  private func date(forDay number: Int) -> Date {
    let cal = Self.calendar
    let day = cal.date(byAdding: .day, value: number - 1, to: firstDay) ?? firstDay
    return cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
  }

  private func dayCell(_ number: Int) -> some View {
    let date = date(forDay: number)
    let key = DateFormatter.yyyyMMdd.string(from: date)
    let summary = summaries[key]
    let isSelected = key == DateFormatter.yyyyMMdd.string(from: selectedDate)
    let isFuture = MonthTimelineSummary.isFutureDay(date)
    let matchingSeconds = summary?.matchingSeconds ?? 0
    let display = searchDisplay
    let showsResults = display.showsResults
    let isMatch = showsResults && matchingSeconds > 0

    return Button {
      onSelectDay(date)
    } label: {
      VStack(alignment: .leading, spacing: 4) {
        Text("\(number)")
          .font(.system(size: 13, weight: isSelected ? .bold : .medium))
          .foregroundColor(theme.textPrimary)
        Spacer(minLength: 0)
        if let summary, summary.totalSeconds > 0 {
          if isMatch {
            // The icon and the matching time twin the accent border, so the
            // highlight does not rely on colour alone.
            HStack(spacing: 3) {
              Image(systemName: "magnifyingglass")
              Text(Self.durationText(matchingSeconds))
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(theme.accent)
          } else {
            Text(Self.durationText(summary.totalSeconds))
              .font(.system(size: 11))
              .foregroundColor(theme.textSecondary)
          }
          categoryBar(summary, date: date).allowsHitTesting(false)
        }
      }
      .padding(8)
      .frame(maxWidth: .infinity, minHeight: 76, maxHeight: 76, alignment: .topLeading)
      .background(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .fill(theme.textPrimary.opacity(0.04))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .strokeBorder(theme.textPrimary.opacity(isSelected ? 0.4 : 0.1), lineWidth: 0.75)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .strokeBorder(theme.accent, lineWidth: 1.5)
          .opacity(isMatch ? 1 : 0)
      )
      .contentShape(Rectangle())
      .opacity(isFuture ? 0.4 : (showsResults && !isMatch ? 0.45 : 1))
      .animation(.easeOut(duration: 0.14), value: isMatch)
      .animation(.easeOut(duration: 0.14), value: showsResults)
    }
    .keyframeAnimator(initialValue: 1.0, trigger: searchFlash) { content, scale in
      // Reduce Motion keeps the static highlight without the pulse.
      content.scaleEffect(isMatch && !reduceMotion ? scale : 1)
    } keyframes: { _ in
      // One 600 ms pulse once the search settles: out quickly, back gently.
      CubicKeyframe(1.05, duration: 0.18)
      CubicKeyframe(1.0, duration: 0.42)
    }
    .buttonStyle(.plain)
    .overlay(alignment: .bottom) {
      if let summary, summary.totalSeconds > 0 {
        // Keep pointer search interaction outside the Button's label, so a
        // segment's first click cannot activate the day button prematurely.
        categoryBar(summary, date: date)
          .padding(.horizontal, 8)
          .padding(.bottom, 8)
      }
    }
    .disabled(isFuture)
    .allowsHitTesting(!isFuture)
  }

  private func categoryBar(_ summary: MonthDaySummary, date: Date) -> some View {
    MonthCategorySearchBar(
      // Until this query's results arrive, the bar draws as if not searching.
      summary: summary, searchQuery: searchDisplay.showsResults ? searchQuery : "",
      colorForKey: color(forCategoryKey:),
      onSelectMatch: { id in
        // A stale result could name an old query's match; open the day instead.
        if searchDisplay.showsResults, let activity = activitiesByID[id] {
          onSelectMatch(date, activity)
        } else {
          onSelectDay(date)
        }
      },
      onSelectDay: { onSelectDay(date) }
    )
  }

  private func color(forCategoryKey key: String) -> Color {
    let matched = categoryStore.categories.first { categoryFilterKey($0.name) == key }
    let category =
      matched ?? categoryStore.categories.first ?? CategoryPersistence.defaultCategories.first!
    return Color(nsColor: NSColor(hex: category.colorHex) ?? .systemBlue)
  }

  static func durationText(_ seconds: TimeInterval) -> String {
    let minutes = Int((seconds / 60).rounded())
    let hours = minutes / 60
    let rest = minutes % 60
    if hours == 0 { return "\(rest)m" }
    return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
  }

  private func load() {
    loadTask?.cancel()
    loadGeneration += 1
    let generation = loadGeneration
    let range = monthRange
    let muted = mutedCategoryKeys
    let idle = idleKeys
    let searchTerms = TimelineSearch.terms(searchQuery)
    if searchTerms.isEmpty { flashedTerms = [] }
    let alreadyFlashed = flashedTerms
    loadTask = Task.detached(priority: .userInitiated) {
      let activities = TimelineActivityLoader.activities(in: range)
      let result = MonthTimelineSummary.summarize(
        activities, mutedCategoryKeys: muted, idleCategoryKeys: idle, searchTerms: searchTerms)
      guard !Task.isCancelled else { return }
      await MainActor.run {
        guard generation == loadGeneration else { return }
        activitiesByID = Dictionary(activities.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        summaries = result
        loadedTerms = searchTerms
        loadedRange = range
        hasAnyActivities = !activities.isEmpty
      }
      // Pulse only once typing pauses, so each keystroke does not set it off,
      // and only for a new query, not the minute refresh.
      guard !searchTerms.isEmpty, searchTerms != alreadyFlashed else { return }
      try? await Task.sleep(for: .milliseconds(350))
      guard !Task.isCancelled else { return }
      await MainActor.run {
        guard generation == loadGeneration else { return }
        flashedTerms = searchTerms
        searchFlash += 1
      }
    }
  }
}

/// Uses the same totals and segment widths before and during search. Only opacity
/// changes. Keeping the renderer separate also allows native pixel verification.
struct MonthCategorySearchBar: View {
  let summary: MonthDaySummary
  let searchQuery: String
  let colorForKey: (String) -> Color
  let onSelectMatch: (String) -> Void
  let onSelectDay: () -> Void

  var body: some View {
    let parts = summary.secondsByCategory.sorted {
      $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
    }
    return GeometryReader { geo in
      HStack(spacing: 0) {
        ForEach(parts, id: \.key) { part in
          let matching = min(part.value, summary.matchingSecondsByCategory[part.key] ?? 0)
          let searching = !TimelineSearch.terms(searchQuery).isEmpty
          HStack(spacing: 0) {
            if matching > 0 {
              Rectangle()
                .fill(colorForKey(part.key))
                .frame(width: geo.size.width * matching / max(summary.totalSeconds, 1))
            }
            Rectangle()
              .fill(colorForKey(part.key))
              .opacity(searching ? 0.2 : 1)
              .frame(width: geo.size.width * (part.value - matching) / max(summary.totalSeconds, 1))
          }
        }
      }
      .frame(height: 4)
      .clipShape(Capsule())
      .allowsHitTesting(false)
      .overlay {
        // A separate interaction layer preserves both the original 4pt layout
        // and capsule pixels without clipping the expanded 16pt hit targets.
        HStack(spacing: 0) {
          ForEach(parts, id: \.key) { part in
            Color.clear
              .frame(width: geo.size.width * part.value / max(summary.totalSeconds, 1), height: 16)
              .contentShape(Rectangle())
              .highPriorityGesture(
                TapGesture(count: 2).exclusively(before: TapGesture())
                  .onEnded { value in
                    switch value {
                    case .first:
                      if let id = summary.firstMatchingIDByCategory[part.key] {
                        onSelectMatch(id)
                      } else {
                        onSelectDay()
                      }
                    case .second:
                      onSelectDay()
                    }
                  }
              )
              .accessibilityLabel(part.key)
              .accessibilityAction(named: Text("Open first search match")) {
                if let id = summary.firstMatchingIDByCategory[part.key] {
                  onSelectMatch(id)
                }
              }
          }
        }
        .frame(height: 16)
      }
    }
    .frame(height: 4)
  }
}
