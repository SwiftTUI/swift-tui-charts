import SwiftTUIViews

#if os(Linux)
  import FoundationEssentials
  import FoundationInternationalization
#else
  import Foundation
#endif

/// If a `CalendarHeatmap` has no explicit `range` or `days`, it uses this range.
/// This range must not depend on wall-clock time. The rendered frame is a pure function of its inputs.
/// Thus, an empty heatmap renders the same cells on every run.
func calendarHeatmapFallbackRange() -> ClosedRange<Date> {
  let reference = Date(timeIntervalSinceReferenceDate: 0)
  return reference...reference
}

/// Returns the minimum-to-maximum date range that `days` covers.
/// If the input is empty, this function returns `nil`.
func inferDateRange(_ days: [DateValue]) -> ClosedRange<Date>? {
  guard let first = days.first else { return nil }
  var lower = first.date
  var upper = first.date
  for entry in days.dropFirst() {
    if entry.date < lower { lower = entry.date }
    if entry.date > upper { upper = entry.date }
  }
  return lower...upper
}

/// First day of the week for a `CalendarHeatmap` row layout.
public enum CalendarHeatmapWeekStart: Hashable, Sendable {
  case sunday  // Sun, Mon, ..., Sat (rows 0..6)
  case monday  // Mon, Tue, ..., Sun (rows 0..6)
}

struct CalendarHeatmapBucket: Equatable, Sendable {
  /// `grid[weekdayRow][weekColumn]`. `nil` means "out of range" or "in range, no data".
  /// The view layer uses the cell date and `range` to distinguish these states.
  var grid: [[Double?]]
  /// Maps a column index to the month label for the first week of a month.
  /// The label can be "Jan" or "Feb", for example.
  /// The value is an empty string for columns that do not start a month.
  var monthHeader: [String]
  /// Maps a row index to a day-of-week label, such as "Mon" or "Wed".
  /// Every other row has a label to keep the grid compact.
  var dayLabels: [String]
}

/// Bins `days` into a 7-row × N-column intensity grid with `calendar` and `weekStart`.
/// Out-of-range and missing cells stay `nil`. The function adds the values for duplicate dates.
func bucketDays(
  _ days: [DateValue],
  range: ClosedRange<Date>,
  calendar: Calendar,
  weekStart: CalendarHeatmapWeekStart
) -> CalendarHeatmapBucket {
  let lower = startOfDay(range.lowerBound, in: calendar)
  let upper = startOfDay(range.upperBound, in: calendar)

  // Snap the range start back to the most recent weekStart so column 0
  // is a whole week.
  let firstColumnDate = startOfWeek(lower, weekStart: weekStart, calendar: calendar)

  let columnCount = max(1, weekColumns(from: firstColumnDate, to: upper, calendar: calendar))
  var grid: [[Double?]] = Array(repeating: Array(repeating: nil, count: columnCount), count: 7)

  // Aggregate values per (row, column) cell, summing duplicates.
  for entry in days {
    let day = startOfDay(entry.date, in: calendar)
    guard day >= lower && day <= upper else { continue }
    let (row, col) = position(
      of: day,
      from: firstColumnDate,
      calendar: calendar)
    guard col >= 0 && col < columnCount else { continue }
    grid[row][col] = (grid[row][col] ?? 0) + entry.value
  }

  let monthHeader = monthHeaderLabels(
    firstColumnDate: firstColumnDate,
    columnCount: columnCount,
    calendar: calendar
  )
  let dayLabels = weekdayLabels(weekStart: weekStart)

  return CalendarHeatmapBucket(grid: grid, monthHeader: monthHeader, dayLabels: dayLabels)
}

// MARK: - Internal date arithmetic

private func startOfDay(_ date: Date, in calendar: Calendar) -> Date {
  calendar.startOfDay(for: date)
}

private func startOfWeek(
  _ date: Date,
  weekStart: CalendarHeatmapWeekStart,
  calendar: Calendar
) -> Date {
  let weekdayUnit = calendar.component(.weekday, from: date)  // 1...7, 1 = Sunday
  let offsetFromStart: Int
  switch weekStart {
  case .sunday: offsetFromStart = (weekdayUnit - 1) % 7
  case .monday: offsetFromStart = (weekdayUnit + 5) % 7  // shift so Monday = 0
  }
  return calendar.date(byAdding: .day, value: -offsetFromStart, to: date) ?? date
}

private func weekColumns(
  from start: Date,
  to end: Date,
  calendar: Calendar
) -> Int {
  let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
  return Int((days / 7)) + 1
}

private func position(
  of day: Date,
  from firstColumnDate: Date,
  calendar: Calendar
) -> (row: Int, col: Int) {
  let daysSinceStart = calendar.dateComponents([.day], from: firstColumnDate, to: day).day ?? 0
  return (row: daysSinceStart % 7, col: daysSinceStart / 7)
}

func monthHeaderLabels(
  firstColumnDate: Date,
  columnCount: Int,
  calendar: Calendar,
  locale: Locale = Locale(identifier: "en_US_POSIX")
) -> [String] {
  let formatter = Date.VerbatimFormatStyle(
    format: "\(month: .abbreviated)", locale: locale,
    timeZone: calendar.timeZone, calendar: calendar)

  var labels = Array(repeating: "", count: columnCount)
  var lastMonth = -1
  for column in 0..<columnCount {
    guard let date = calendar.date(byAdding: .day, value: column * 7, to: firstColumnDate) else {
      continue
    }
    let month = calendar.component(.month, from: date)
    if month != lastMonth {
      labels[column] = formatter.format(date)
      lastMonth = month
    }
  }
  return labels
}

private func weekdayLabels(weekStart: CalendarHeatmapWeekStart) -> [String] {
  // Label Mon/Wed/Fri (the canonical weekday markers in GitHub-style
  // heatmaps) regardless of week-start orientation. Row indices shift
  // with the week start so the labels land on the right days:
  //   .sunday → rows 0..6 = Sun..Sat → label rows 1, 3, 5
  //   .monday → rows 0..6 = Mon..Sun → label rows 0, 2, 4
  switch weekStart {
  case .sunday:
    return ["", "Mon", "", "Wed", "", "Fri", ""]
  case .monday:
    return ["Mon", "", "Wed", "", "Fri", "", ""]
  }
}

// MARK: - Mark geometry

/// The mark geometry of a calendar heatmap: for each week column of the grid, two numbers
/// for each of its seven days, in row order.
///
/// The first is 1 for a day with data and 0 for a cell without data. The second is the
/// intensity of the day, from 0 through 1. A day whose value is 0 has the intensity 0, and
/// only such a day does.
func calendarHeatmapMarks(
  grid: [[Double?]]
) -> [[Double]] {
  let maximumValue = max(1, grid.flatMap { $0 }.compactMap { $0 }.map(abs).max() ?? 1)
  let columnCount = grid.first?.count ?? 0
  return (0..<columnCount).map { column in
    grid.flatMap { row -> [Double] in
      guard let cell = row[column] else { return [0, 0] }
      if cell == 0 { return [1, 0] }
      let fraction = min(max(abs(cell) / maximumValue, 0), 1)
      // A value that is not a number draws at the full intensity.
      if fraction.isNaN { return [1, 1] }
      return [1, max(fraction, .leastNonzeroMagnitude)]
    }
  }
}

/// The identity of the first week column of a heatmap: the whole days from the reference
/// date to the first day of that column, in `calendar`. The column after it is 7 days later.
///
/// A week keeps this number when the range of the heatmap changes, so the mark geometry of two
/// ranges matches by date and not by the position of a cell in the grid.
func calendarHeatmapFirstColumnDay(
  range: ClosedRange<Date>,
  calendar: Calendar,
  weekStart: CalendarHeatmapWeekStart
) -> Int {
  let first = startOfWeek(
    startOfDay(range.lowerBound, in: calendar), weekStart: weekStart, calendar: calendar)
  let reference = startOfDay(Date(timeIntervalSinceReferenceDate: 0), in: calendar)
  return calendar.dateComponents([.day], from: reference, to: first).day ?? 0
}

// MARK: - View body helpers

/// Draws the grid with its month header, day labels and scale legend. `marks` holds the
/// geometry of the week columns of `bucket.grid`, in the layout of
/// `calendarHeatmapMarks(grid:)`.
@MainActor
@ViewBuilder
func calendarHeatmapBody(
  rendering: HeatmapRendering,
  bucket: CalendarHeatmapBucket,
  marks: [[Double]],
  cellWidth: Int,
  tone: BannerTone,
  showsMonthHeader: Bool,
  showsDayLabels: Bool,
  showsScaleLegend: Bool
) -> some View {
  let effectiveWidth = max(1, cellWidth)
  let accentStyle =
    tone == .automatic
    ? AnyShapeStyle(.tint)
    : metricAccentStyle(for: tone)
  VStack(alignment: .leading, spacing: 0) {
    if showsMonthHeader {
      calendarHeatmapMonthHeaderRow(
        labels: bucket.monthHeader,
        cellWidth: effectiveWidth,
        leadingPad: showsDayLabels ? dayLabelColumnWidth : 0
      )
    }
    ForEach(Array(stride(from: 0, to: 7, by: rendering.stride)), id: \.self) { row in
      HStack(alignment: .center, spacing: 0) {
        if showsDayLabels {
          let dayLabel =
            rendering.paired && bucket.dayLabels[row].isEmpty && row < 6
            ? bucket.dayLabels[row + 1] : bucket.dayLabels[row]
          Text(dayLabel)
            .foregroundStyle(.foreground)
            .frame(width: dayLabelColumnWidth, height: 1, alignment: .trailing)
        }
        ForEach(bucket.grid[row].indices, id: \.self) { column in
          let week = marks[column]
          if rendering.palette != nil {
            let top = week[2 * row] == 1 ? week[2 * row + 1] : nil
            let bottom =
              rendering.paired && row < 6 && week[2 * row + 2] == 1 ? week[2 * row + 3] : nil
            rendering.cell(
              top: rendering.color(top, tone: tone), bottom: rendering.color(bottom, tone: tone),
              width: effectiveWidth)
          } else {
            Text(
              String(
                repeating: calendarHeatmapGlyph(
                  isPresent: week[2 * row] == 1, intensity: week[2 * row + 1]),
                count: effectiveWidth)
            )
            .foregroundStyle(accentStyle)
          }
        }
      }
    }
    if showsScaleLegend {
      calendarHeatmapScaleLegendRow(rendering: rendering, tone: tone, accentStyle: accentStyle)
    }
  }
}

private let dayLabelColumnWidth = 4

private func calendarHeatmapGlyph(isPresent: Bool, intensity: Double) -> String {
  guard isPresent else { return " " }  // out of range → space
  if intensity == 0 { return "·" }  // in range, no activity → dot
  return intensityRampGlyph(fraction: intensity)
}

@MainActor
@ViewBuilder
private func calendarHeatmapMonthHeaderRow(
  labels: [String],
  cellWidth: Int,
  leadingPad: Int
) -> some View {
  HStack(alignment: .center, spacing: 0) {
    if leadingPad > 0 {
      Text(String(repeating: " ", count: leadingPad))
    }
    ForEach(labels.indices, id: \.self) { column in
      let label = labels[column]
      let padded =
        label.isEmpty
        ? String(repeating: " ", count: cellWidth)
        : String((label + String(repeating: " ", count: cellWidth)).prefix(cellWidth))
      Text(padded)
        .foregroundStyle(.separator)
    }
  }
}

@MainActor
@ViewBuilder
private func calendarHeatmapScaleLegendRow(
  rendering: HeatmapRendering, tone: BannerTone,
  accentStyle: AnyShapeStyle
) -> some View {
  HStack(alignment: .center, spacing: 1) {
    Text("Less").foregroundStyle(.separator)
    ForEach(0..<4, id: \.self) { step in
      let fraction = Double(step + 1) / 4
      if let color = rendering.color(fraction, tone: tone) {
        Text(" ").cellBackground(color)
      } else {
        Text(intensityRampGlyph(fraction: fraction - 0.125)).foregroundStyle(accentStyle)
      }
    }
    Text("More").foregroundStyle(.separator)
  }
}

/// Uses the same day buckets, range and calendar as the painted heatmap.
func calendarHeatmapData(
  bucket: CalendarHeatmapBucket, range: ClosedRange<Date>, calendar: Calendar,
  weekStart: CalendarHeatmapWeekStart
) -> [ChartDataRecord] {
  let lower = calendar.startOfDay(for: range.lowerBound)
  let upper = calendar.startOfDay(for: range.upperBound)
  let first = startOfWeek(lower, weekStart: weekStart, calendar: calendar)
  var day = lower
  var records: [ChartDataRecord] = []
  let formatter = Date.VerbatimFormatStyle(
    format: "\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits)",
    locale: Locale(identifier: "en_US_POSIX"), timeZone: calendar.timeZone, calendar: calendar)
  while day <= upper {
    let (row, column) = position(of: day, from: first, calendar: calendar)
    let value = bucket.grid[row][column]
    let detail =
      (value == nil ? "No data; " : "Daily aggregate; ")
      + "\(String(describing: calendar.identifier)), \(calendar.timeZone.identifier)"
    records.append(
      .init(
        formatter.format(day), value: value, series: "Daily total",
        detail: detail, id: String(day.timeIntervalSinceReferenceDate)))
    guard let next = calendar.date(byAdding: .day, value: 1, to: day), next > day else { break }
    day = next
  }
  return records
}
