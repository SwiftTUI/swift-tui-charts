import Foundation
import SwiftTUICharts
import SwiftTUIRuntime

/// Every chart that animates a data change.
enum AnimatedChart: String, CaseIterable, Sendable, CustomStringConvertible {
  case meter
  case thresholdGauge
  case bulletChart
  case barChart
  case columnChart
  case heatStrip
  case comparisonChart
  case stackedBarChart
  case sparkline
  case calendarHeatmap
  case lineChart
  case areaChart
  case stepChart

  var description: String { rawValue }
}

private func stagedSeries(
  _ stage: Int, style: LineChartSeriesStyle, _ levels: [Double]...
) -> [LineChartSeries] {
  let stageLevels = levels[min(max(stage, 0), levels.count - 1)]
  return [
    .init(
      "cpu",
      points: stageLevels.enumerated().map { .init(x: Double($0.offset), y: $0.element) },
      style: style)
  ]
}

private func stagedDays(_ stage: Int, _ value: (Int) -> [Int]) -> [DateValue] {
  (0..<14).map { day -> DateValue in
    let values = value(day)
    return DateValue(
      chartAnimationDate(day: day), value: Double(values[min(max(stage, 0), values.count - 1)]))
  }
}

/// Draws one `AnimatedChart` with the data of `stage`, with its standard title and summary.
///
/// Each chart has three stages of data with one shape: the same number of entries, samples,
/// series and points. The summaries, value labels and scales of the stages differ where the
/// chart has them.
struct AnimatedChartView: View {
  var chart: AnimatedChart
  var stage: Int

  private func value(_ values: Double...) -> Double {
    values[min(max(stage, 0), values.count - 1)]
  }

  private func line(_ style: LineChartSeriesStyle) -> some View {
    LineChart(
      "Trend",
      series: stagedSeries(
        stage, style: style, [0, 1, 2, 3, 4, 5], [50, 40, 30, 20, 10, 0], [10, 40, 0, 50, 20, 30]),
      height: 5, width: 30)
  }

  var body: some View {
    switch chart {
    case .meter:
      Meter("Load", value: value(20, 80, 5), total: 100)
    case .thresholdGauge:
      ThresholdGauge(
        "Heat", value: value(10, 90, 40), total: 100,
        bands: [
          .init(upTo: 50, tone: .success), .init(upTo: 80, tone: .warning),
          .init(upTo: 100, tone: .critical),
        ])
    case .bulletChart:
      BulletChart("Goal", value: value(20, 90, 50), target: value(80, 30, 60), total: 100)
    case .barChart:
      BarChart(
        "Queues",
        entries: [
          .init("api", value: value(2, 16, 9)), .init("jobs", value: value(8, 4, 12)),
        ])
    case .columnChart:
      ColumnChart(
        "Load",
        entries: [
          .init("a", value: value(1, 8, 4)), .init("b", value: value(8, 2, 6)),
          .init("c", value: value(4, 4, 1)),
        ], chartHeight: 6)
    case .heatStrip:
      HeatStrip(
        "Heat",
        entries: [
          .init("a", value: value(1, 8, 4)), .init("b", value: value(8, 1, 6)),
          .init("c", value: value(0, 5, 8)),
        ])
    case .comparisonChart:
      ComparisonChart(
        "Plan",
        entries: [
          .init("q1", current: value(2, 9, 5), baseline: value(8, 3, 6)),
          .init("q2", current: value(6, 1, 9), baseline: value(2, 7, 4)),
        ])
    case .stackedBarChart:
      StackedBarChart(
        "Mix",
        entries: [
          .init("a", value: value(2, 12, 6), tone: .info),
          .init("b", value: value(14, 4, 10), tone: .success),
        ])
    case .sparkline:
      Sparkline(
        "Traffic",
        values: [
          value(1, 8, 4), value(2, 6, 8), value(3, 4, 1), value(4, 3, 6), value(6, 2, 2),
          value(8, 1, 3),
        ])
    case .calendarHeatmap:
      CalendarHeatmap(
        "Activity",
        days: stagedDays(stage) { day in [day % 5 * 2, (13 - day) % 5 * 2, day % 3 * 4] },
        calendar: chartAnimationCalendar)
    case .lineChart:
      line(.line)
    case .areaChart:
      line(.area)
    case .stepChart:
      line(.step)
    }
  }
}

/// Draws one `AnimatedChart` with two stages of data that differ only in the marks.
///
/// The title, the summary, the entry labels and the scale of the two stages are the same, so
/// a frame that draws the marks of one stage equals the static render of that stage. Two
/// charts cannot keep everything else the same: the rows of a bar chart and of a comparison
/// chart end with the value of the entry. `markColumns` names the columns of their tracks.
struct MarksOnlyChartView: View {
  var chart: AnimatedChart
  var stage: Int

  /// The columns that hold the marks, for the charts whose rows also show a value.
  static func markColumns(of chart: AnimatedChart) -> Range<Int>? {
    switch chart {
    case .barChart, .comparisonChart:
      // A row is a label of 8 columns, a space, then the track of 12 cells.
      9..<21
    default:
      nil
    }
  }

  private func value(_ values: Double...) -> Double {
    values[min(max(stage, 0), values.count - 1)]
  }

  private func line(_ style: LineChartSeriesStyle) -> some View {
    // The two stages have the same domain, so the axes are the same.
    LineChart(
      "Trend",
      series: stagedSeries(stage, style: style, [0, 10, 20, 30, 40, 50], [50, 20, 40, 0, 30, 10]),
      height: 5, width: 30)
  }

  var body: some View {
    switch chart {
    case .meter:
      Meter(
        value: value(20, 80), total: 100, label: { Text("Load") },
        currentValueLabel: { Text("now") })
    case .thresholdGauge:
      ThresholdGauge(
        value: value(10, 90), total: 100,
        bands: [.init(upTo: 50, tone: .success), .init(upTo: 100, tone: .critical)],
        label: { Text("Heat") }, summary: { Text("now") })
    case .bulletChart:
      BulletChart(
        value: value(20, 90), target: value(80, 30), total: 100, label: { Text("Goal") },
        summary: { Text("now") })
    case .barChart:
      BarChart(
        entries: [.init("api", value: value(2, 8)), .init("jobs", value: value(8, 3))],
        label: { Text("Queues") }, summary: { Text("now") })
    case .columnChart:
      ColumnChart(
        entries: [
          .init("a", value: value(1, 8)), .init("b", value: value(8, 2)),
          .init("c", value: value(4, 5)),
        ], chartHeight: 6, label: { Text("Load") }, summary: { Text("now") })
    case .heatStrip:
      HeatStrip(
        entries: [
          .init("a", value: value(1, 8)), .init("b", value: value(8, 1)),
          .init("c", value: value(0, 5)),
        ], label: { Text("Heat") }, summary: { Text("now") })
    case .comparisonChart:
      ComparisonChart(
        // With the automatic tone, the color of a track follows the sign of the change.
        entries: [
          .init("q1", current: value(2, 9), baseline: value(8, 3), total: 10, tone: .info),
          .init("q2", current: value(6, 1), baseline: value(2, 7), total: 10, tone: .info),
        ], label: { Text("Plan") }, summary: { Text("now") })
    case .stackedBarChart:
      StackedBarChart(
        entries: [
          .init("a", value: value(2, 9), tone: .info),
          .init("b", value: value(11, 3), tone: .success),
          .init("c", value: value(1, 2), tone: .warning),
        ], total: 20, label: { Text("Mix") }, summary: { Text("now") })
    case .sparkline:
      Sparkline(
        values: [
          value(1, 8), value(2, 6), .nan, value(4, 3), value(6, 2), value(8, 1),
        ], label: { Text("Traffic") }, summary: { Text("now") })
    case .calendarHeatmap:
      CalendarHeatmap(
        "Activity",
        days: stagedDays(stage) { day in [day % 5 * 2, (13 - day) % 5 * 2] }
          .filter { $0.date != chartAnimationDate(day: 4) },
        calendar: chartAnimationCalendar)
    case .lineChart:
      line(.line)
    case .areaChart:
      line(.area)
    case .stepChart:
      line(.step)
    }
  }
}
