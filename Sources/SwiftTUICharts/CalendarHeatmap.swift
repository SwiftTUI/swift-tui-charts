import SwiftTUIViews

#if os(Linux)
  public import FoundationEssentials
#else
  public import Foundation
#endif

/// A GitHub-style weekday × week intensity grid for daily activity data.
public struct CalendarHeatmap<Label: View, Summary: View>: View {
  public var days: [DateValue]
  public var range: ClosedRange<Date>?
  public var weekStart: CalendarHeatmapWeekStart
  public var calendar: Calendar
  public var cellWidth: Int
  public var showsMonthHeader: Bool
  public var showsDayLabels: Bool
  public var showsScaleLegend: Bool
  public var tone: BannerTone

  @Environment(\.heatmapRendering) private var rendering
  private let label: Label
  private let summary: Summary
  private let accessibilitySummary: String?

  public init(
    days: [DateValue],
    range: ClosedRange<Date>? = nil,
    weekStart: CalendarHeatmapWeekStart = .sunday,
    calendar: Calendar,
    cellWidth: Int = 1,
    showsMonthHeader: Bool = true,
    showsDayLabels: Bool = true,
    showsScaleLegend: Bool = true,
    tone: BannerTone = .automatic,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.init(
      days: days,
      range: range,
      weekStart: weekStart,
      calendar: calendar,
      cellWidth: cellWidth,
      showsMonthHeader: showsMonthHeader,
      showsDayLabels: showsDayLabels,
      showsScaleLegend: showsScaleLegend,
      tone: tone,
      accessibilitySummary: nil,
      label: label,
      summary: summary
    )
  }

  private init(
    days: [DateValue],
    range: ClosedRange<Date>?,
    weekStart: CalendarHeatmapWeekStart,
    calendar: Calendar,
    cellWidth: Int,
    showsMonthHeader: Bool,
    showsDayLabels: Bool,
    showsScaleLegend: Bool,
    tone: BannerTone,
    accessibilitySummary: String?,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.days = days
    self.range = range
    self.weekStart = weekStart
    self.calendar = calendar
    self.cellWidth = cellWidth
    self.showsMonthHeader = showsMonthHeader
    self.showsDayLabels = showsDayLabels
    self.showsScaleLegend = showsScaleLegend
    self.tone = tone
    self.accessibilitySummary = accessibilitySummary
    self.label = label()
    self.summary = summary()
  }

  public var body: some View {
    let effectiveRange = range ?? inferDateRange(days) ?? calendarHeatmapFallbackRange()
    let bucket = bucketDays(days, range: effectiveRange, calendar: calendar, weekStart: weekStart)
    // The mark geometry: whether each cell of the grid has data, and its intensity, for each
    // week column. The geometry holds a week under the day number of its first day, so a day
    // matches itself when the range changes.
    let marks = calendarHeatmapMarks(grid: bucket.grid)
    let firstDay = calendarHeatmapFirstColumnDay(
      range: effectiveRange, calendar: calendar, weekStart: weekStart)
    let geometry = ChartKeyedMarkVector(
      Dictionary(
        uniqueKeysWithValues: marks.indices.map {
          (firstDay + 7 * $0, ChartMarkVector(marks[$0]))
        }))

    VStack(alignment: .leading, spacing: 0) {
      chartHeader(label: label, summary: summary, accessibilitySummary: accessibilitySummary)
      ChartMarks(
        geometry: geometry,
        data: calendarHeatmapData(
          bucket: bucket, range: effectiveRange, calendar: calendar, weekStart: weekStart),
        title: "CalendarHeatmap data"
      ) { sample in
        VStack(alignment: .leading, spacing: 0) {
          calendarHeatmapBody(
            rendering: rendering,
            bucket: bucket,
            marks: marks.indices.map { column in
              chartDrawnMarks(
                sample?[firstDay + 7 * column], authored: marks[column], coordinates: 1)
                ?? marks[column]
            },
            cellWidth: cellWidth,
            tone: tone,
            showsMonthHeader: showsMonthHeader,
            showsDayLabels: showsDayLabels,
            showsScaleLegend: showsScaleLegend
          )
        }
      }
    }
  }
}

extension CalendarHeatmap where Label == EmptyView, Summary == Text {
  public init(
    days: [DateValue],
    range: ClosedRange<Date>? = nil,
    weekStart: CalendarHeatmapWeekStart = .sunday,
    calendar: Calendar,
    cellWidth: Int = 1,
    showsMonthHeader: Bool = true,
    showsDayLabels: Bool = true,
    showsScaleLegend: Bool = true,
    tone: BannerTone = .automatic
  ) {
    let summary = "\(days.count) days"
    self.init(
      days: days,
      range: range,
      weekStart: weekStart,
      calendar: calendar,
      cellWidth: cellWidth,
      showsMonthHeader: showsMonthHeader,
      showsDayLabels: showsDayLabels,
      showsScaleLegend: showsScaleLegend,
      tone: tone,
      accessibilitySummary: summary,
      label: { EmptyView() },
      summary: { Text(summary) }
    )
  }
}

extension CalendarHeatmap where Label == Text, Summary == Text {
  public init<S: StringProtocol>(
    _ title: S,
    days: [DateValue],
    range: ClosedRange<Date>? = nil,
    weekStart: CalendarHeatmapWeekStart = .sunday,
    calendar: Calendar,
    cellWidth: Int = 1,
    showsMonthHeader: Bool = true,
    showsDayLabels: Bool = true,
    showsScaleLegend: Bool = true,
    tone: BannerTone = .automatic
  ) {
    let title = String(title)
    let summary = "\(days.count) days"
    self.init(
      days: days,
      range: range,
      weekStart: weekStart,
      calendar: calendar,
      cellWidth: cellWidth,
      showsMonthHeader: showsMonthHeader,
      showsDayLabels: showsDayLabels,
      showsScaleLegend: showsScaleLegend,
      tone: tone,
      accessibilitySummary: chartAccessibilityLabel(title: title, summary: summary),
      label: { Text(title) },
      summary: { Text(summary) }
    )
  }
}

extension CalendarHeatmap {
  /// Shows or hides the "Less ░ ▒ ▓ █ More" scale legend below the grid.
  /// `.hidden` hides the legend. `.bottom` and `.top` show the legend.
  /// `CalendarHeatmap` currently fixes the position at the bottom.
  public func chartLegend(_ config: LineChartLegendConfig) -> Self {
    var copy = self
    copy.showsScaleLegend = (config.position != .hidden)
    return copy
  }
}
