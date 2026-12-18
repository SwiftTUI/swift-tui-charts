import SwiftTUI
import SwiftTUICharts

/// The colors of the gallery. They are fixed, so the gallery looks the same in every terminal.
enum Palette {
  static let screen = Color(hexRGB: 0x0E141B)
  static let stage = Color(hexRGB: 0x17212E)
  static let edge = Color(hexRGB: 0x2B3A4D)
  static let text = Color(hexRGB: 0xE6EBF2)
  static let muted = Color(hexRGB: 0x8E9BB0)
  static let accent = Color(hexRGB: 0x9DB4FF)
  static let code = Color(hexRGB: 0x8FE3C8)

  /// The terminal that the charts are drawn for. A chart takes its colors from the semantic
  /// styles of the terminal, such as `.tint`, `.success` and `.separator`, and the framework
  /// derives those from the colors of the terminal. Here they are derived from the stage, so
  /// a chart has the same contrast on the stage whatever the colors of the terminal are.
  static let appearance = TerminalAppearance(
    foregroundColor: text, backgroundColor: stage, tintColor: accent)
}

/// One chart of the gallery on its background, at a fixed size.
///
/// The stage is complete on its own: it sets its colors and its size, and reads nothing from
/// the screen around it. `ChartStage(chart: .barChart, dataset: 1)` is the bar chart with the
/// second reading, at ``standardSize``.
struct ChartStage: View {
  /// The size of a stage when none is given, and the space that it has for the chart. Every
  /// chart of the gallery fits in that space with every reading.
  static let standardSize = CellSize(width: 56, height: 14)
  static let contentSize = CellSize(width: 52, height: 12)

  let chart: GalleryChart
  /// The index of the reading. An index past the last reading starts again at the first.
  var dataset = 0
  var size = Self.standardSize

  var body: some View {
    let readings = Microgrid.readings
    let index = (dataset % readings.count + readings.count) % readings.count
    // The chart is in the middle of the stage. On a stage that is too small for the chart,
    // the chart keeps its top leading corner, where its title is.
    let alignment = Alignment(
      horizontal: size.width < Self.contentSize.width ? .leading : .center,
      vertical: size.height < chart.height ? .top : .center)
    GalleryChartView(chart: chart, now: readings[index])
      .fixedSize()
      .frame(width: size.width, height: size.height, alignment: alignment)
      .foregroundStyle(Palette.text)
      .background(Palette.stage)
      .clipped()
      .environment(\.terminalAppearance, Palette.appearance)
  }
}

/// The chart of one entry with one reading, at the size that the chart takes for itself.
///
/// A new reading changes the values that a chart is given, and never the place of the chart
/// in the view tree. So a change of reading inside `withAnimation` animates every chart that
/// can animate its values.
///
/// The lines of a case below its `snippet` comment are the code that the screen shows for the
/// entry. `GalleryChart.code` holds a copy of them, and a test compares the two.
struct GalleryChartView: View {
  let chart: GalleryChart
  let now: Reading

  var body: some View {
    let limits = Microgrid.limits
    VStack(alignment: .leading, spacing: 1) {
      switch chart {
      case .meter:
        // snippet: meter
        Meter("Battery", value: now.charge, tone: .success, barWidth: 44)
        Meter("Solar", value: now.solar, total: 12, tone: .warning, barWidth: 44)
        Meter("Wind", value: now.wind, total: 8, tone: .info, barWidth: 44)
      case .thresholdGauge:
        // snippet: threshold-gauge
        ForEach(now.feeders, id: \.name) { feeder in
          ThresholdGauge(
            feeder.name, value: feeder.load, total: 120, bands: limits, barWidth: 44)
        }
      case .barChart:
        // snippet: bar-chart
        BarChart(
          "Output by unit (kW)", entries: now.units, barWidth: 30, labelWidth: 11)
      case .columnChart:
        // snippet: column-chart
        ColumnChart(
          "Energy by hour (kWh)", entries: now.hours, chartHeight: 8, columnWidth: 3)
      case .comparisonChart:
        // snippet: comparison-chart
        ComparisonChart(
          "Today against forecast (kWh)", entries: now.sources, barWidth: 28)
      case .bulletChart:
        // snippet: bullet-chart
        ForEach(now.goals, id: \.name) { goal in
          BulletChart(
            goal.name, value: goal.value, target: goal.target, total: goal.limit,
            barWidth: 44)
        }
      case .stackedBarChart:
        // snippet: stacked-bar-chart
        StackedBarChart("Supply mix (kW)", entries: now.mix, barWidth: 48)
        StackedBarChart(
          "Share of the 24 kW installed", entries: now.mix, total: 24, barWidth: 48)
        Legend(items: now.mix.map { LegendItem($0.label, tone: $0.tone) })
      case .sparkline:
        // snippet: sparkline
        Sparkline("Wind speed (m/s)", values: now.windSpeed, tone: .info)
        Sparkline("Irradiance (W/m²)", values: now.irradiance, tone: .warning)
        Sparkline("Frequency (Hz)", values: now.frequency)
      case .heatStrip:
        // snippet: heat-strip
        HeatStrip("Demand per two hours", entries: now.demandBlocks, cellWidth: 3)
        HeatStrip("Solar per two hours", entries: now.solarBlocks, cellWidth: 3)
      case .calendarHeatmap:
        // snippet: calendar-heatmap
        CalendarHeatmap(
          "Solar yield per day (kWh)", days: now.yield, weekStart: .monday,
          calendar: Microgrid.calendar, tone: .warning)
      case .lineChart:
        // snippet: line-chart
        let series = [
          LineChartSeries("Used", points: now.used, tone: .warning),
          LineChartSeries("Generated", points: now.generated, tone: .success),
        ]
        LineChart("Energy per day (kWh)", series: series, height: 8, width: 52)
          .chartXAxis(.dates(every: .month))
      case .areaChart:
        // snippet: area-chart
        let surplus = LineChartSeries("Surplus", points: now.surplus, style: .area)
        LineChart("Surplus power (kW)", series: [surplus], height: 8, width: 52)
          .chartXAxis(.values(count: 5))
          .chartYAxis(.values(count: 3))
          .chartBaseline(.zero)
          .chartLegend(.hidden)
      case .stepChart:
        // snippet: step-chart
        let series = [
          LineChartSeries("Plan", points: now.plan, style: .step, tone: .info),
          LineChartSeries("Actual", points: now.actual, style: .step),
        ]
        LineChart("Battery dispatch (kW)", series: series, height: 8, width: 52)
          .chartLegend(.top)
      case .timeline:
        // snippet: timeline
        Timeline(now.events)
      case .legend:
        // snippet: legend
        Legend("Supplying the island", items: now.online)
        Legend(items: Microgrid.states, itemSpacing: 4) {
          Text("State of a feeder").bold()
        }
      }
    }
  }
}
