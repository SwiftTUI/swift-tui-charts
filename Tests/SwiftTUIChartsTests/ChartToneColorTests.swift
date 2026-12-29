import Foundation
import SwiftTUICharts
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

/// A chart family that takes a tone.
enum TonedChart: String, CaseIterable, Sendable, CustomStringConvertible {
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
  case timeline
  case legend

  var description: String { rawValue }
}

/// Draws one chart family with every mark in `tone`.
private struct TonedChartView: View {
  var chart: TonedChart
  var tone: BannerTone

  var body: some View {
    switch chart {
    case .meter:
      Meter(value: 60, total: 100, tone: tone)
    case .thresholdGauge:
      ThresholdGauge(value: 60, total: 100, bands: [.init(upTo: 100, tone: tone)])
    case .bulletChart:
      BulletChart(value: 60, target: 80, total: 100, tone: tone)
    case .barChart:
      BarChart(entries: [.init("a", value: 4, tone: tone)])
    case .columnChart:
      ColumnChart(entries: [.init("a", value: 4, tone: tone)])
    case .heatStrip:
      HeatStrip(entries: [.init("a", value: 4, tone: tone)])
    case .comparisonChart:
      ComparisonChart(entries: [.init("a", current: 4, baseline: 0, tone: tone)])
    case .stackedBarChart:
      StackedBarChart(entries: [.init("a", value: 4, tone: tone)])
    case .sparkline:
      Sparkline(values: [1, 3, 2], tone: tone)
    case .calendarHeatmap:
      CalendarHeatmap(
        days: [DateValue(Date(timeIntervalSinceReferenceDate: 43_200), value: 4)],
        calendar: toneCalendar, showsMonthHeader: false, showsDayLabels: false,
        showsScaleLegend: false, tone: tone)
    case .lineChart:
      LineChart(
        series: [.init("a", points: [.init(x: 0, y: 0), .init(x: 1, y: 1)], tone: tone)],
        height: 3, width: 20
      ).chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
    case .timeline:
      Timeline([.init("a", tone: tone)])
    case .legend:
      Legend(items: [.init("a", tone: tone)])
    }
  }
}

private let toneCalendar: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(secondsFromGMT: 0)!
  return calendar
}()

@MainActor
@Suite("Chart tone colors")
struct ChartToneColorTests {
  private func render<V: View>(_ view: V, colorCues: Bool = false) -> RenderResult {
    var environment = EnvironmentValues()
    environment.accessibilityPreferences.differentiateWithoutColor = colorCues
    return ContractTestRenderer().render(
      view,
      context: .init(identity: testIdentity("ChartTone"), environmentValues: environment),
      proposal: .init(width: 40, height: 12))
  }

  /// The ink colors of visible marks, including painted heat-map backgrounds. The target marker of a bullet
  /// chart is not counted: it has the warning color whatever the tone of the chart is.
  private func colors<V: View>(_ view: V) -> [Color] {
    var colors: [Color] = []
    for cell in render(view).rasterSurface.cells.joined()
    where !"◆◇".contains(cell.character) {
      let ink = cell.character == " " ? cell.style?.backgroundColor : cell.style?.foregroundColor
      if let color = ink, !colors.contains(color) {
        colors.append(color)
      }
    }
    return colors
  }

  /// The color that the terminal gives to a semantic style.
  private func color(of style: some ShapeStyle) throws -> Color {
    try #require(colors(Text("x").foregroundStyle(style)).first)
  }

  @Test("The tones of a status have four different colors")
  func statusTonesDiffer() throws {
    let warning = try color(of: .warning)
    let danger = try color(of: .danger)
    #expect(warning != danger)
    let status = [try color(of: .info), try color(of: .success), warning, danger]
    #expect(distinctCount(status) == 4)

    // A gauge with a band for each status draws each band in its own color.
    let gauge = colors(
      ThresholdGauge(
        value: 0, total: 90,
        bands: [
          .init(upTo: 30, tone: .success), .init(upTo: 60, tone: .warning),
          .init(upTo: 90, tone: .critical),
        ],
        barWidth: 12, label: { EmptyView() }, summary: { EmptyView() }))
    #expect(gauge == [try color(of: .success), warning, danger])
  }

  @Test("Every chart draws the critical tone in the danger color", arguments: TonedChart.allCases)
  func criticalIsDanger(chart: TonedChart) throws {
    let background = chart == .heatStrip || chart == .calendarHeatmap
    let warning =
      try background
      ? #require(colors(Text(" ").cellBackground(.warning)).first) : color(of: .warning)
    let danger =
      try background
      ? #require(colors(Text(" ").cellBackground(.danger)).first) : color(of: .danger)
    let critical = colors(TonedChartView(chart: chart, tone: .critical))
    #expect(critical.contains(danger))
    #expect(!critical.contains(warning))
    let warned = colors(TonedChartView(chart: chart, tone: .warning))
    #expect(warned.contains(warning))
    #expect(!warned.contains(danger))
  }

  @Test("The tone cue and the chart data name the critical tone")
  func criticalIsNamed() {
    let chart = BarChart(entries: [
      .init("a", value: 4, tone: .warning), .init("b", value: 2, tone: .critical),
    ])
    let cued = render(chart, colorCues: true)
    let rows = cued.rasterSurface.lines
    #expect(rows.contains { $0.contains("a") && $0.hasSuffix("[Warning]") })
    #expect(rows.contains { $0.contains("b") && $0.hasSuffix("[Critical]") })

    let spoken = renderLinearAccessibilityOutput(render(chart).semanticSnapshot)
    #expect(spoken.contains("a, Value 4.0, Warning"))
    let records = render(Timeline([.init("Overload", tone: .critical)])).semanticSnapshot
    #expect(renderLinearAccessibilityOutput(records).contains("Overload, Critical"))
  }
}
