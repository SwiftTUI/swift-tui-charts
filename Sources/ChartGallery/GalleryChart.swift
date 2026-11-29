import SwiftTUI

/// The charts that the gallery shows: one entry for each chart view in the library, in the
/// order of the list. `LineChart` has an entry for each style of series.
enum GalleryChart: String, CaseIterable, Sendable, ExpressibleByArgument {
  case meter
  case thresholdGauge = "threshold-gauge"
  case barChart = "bar-chart"
  case columnChart = "column-chart"
  case comparisonChart = "comparison-chart"
  case bulletChart = "bullet-chart"
  case stackedBarChart = "stacked-bar-chart"
  case sparkline
  case heatStrip = "heat-strip"
  case calendarHeatmap = "calendar-heatmap"
  case lineChart = "line-chart"
  case areaChart = "area-chart"
  case stepChart = "step-chart"
  case timeline
  case legend

  /// The name shown in the list and above the stage.
  var title: String {
    switch self {
    case .meter: "Meter"
    case .thresholdGauge: "Threshold gauge"
    case .barChart: "Bar chart"
    case .columnChart: "Column chart"
    case .comparisonChart: "Comparison chart"
    case .bulletChart: "Bullet chart"
    case .stackedBarChart: "Stacked bar chart"
    case .sparkline: "Sparkline"
    case .heatStrip: "Heat strip"
    case .calendarHeatmap: "Calendar heatmap"
    case .lineChart: "Line chart"
    case .areaChart: "Area chart"
    case .stepChart: "Step chart"
    case .timeline: "Timeline"
    case .legend: "Legend"
    }
  }

  /// The name of the view in `SwiftTUICharts` that the entry shows.
  var view: String {
    switch self {
    case .meter: "Meter"
    case .thresholdGauge: "ThresholdGauge"
    case .barChart: "BarChart"
    case .columnChart: "ColumnChart"
    case .comparisonChart: "ComparisonChart"
    case .bulletChart: "BulletChart"
    case .stackedBarChart: "StackedBarChart"
    case .sparkline: "Sparkline"
    case .heatStrip: "HeatStrip"
    case .calendarHeatmap: "CalendarHeatmap"
    case .lineChart, .areaChart, .stepChart: "LineChart"
    case .timeline: "Timeline"
    case .legend: "Legend"
    }
  }

  /// The case of `LineChartSeriesStyle` that the entry shows, for an entry of `LineChart`.
  var seriesStyle: String? {
    switch self {
    case .lineChart: "line"
    case .areaChart: "area"
    case .stepChart: "step"
    default: nil
    }
  }

  /// The rows of the chart with the reading that makes it tallest. In a short terminal the
  /// stage keeps this many rows before the code and the description have any.
  var height: Int {
    switch self {
    case .comparisonChart, .legend: 5
    case .barChart, .stackedBarChart, .heatStrip: 7
    case .meter, .thresholdGauge, .bulletChart, .sparkline, .timeline: 8
    case .columnChart, .calendarHeatmap: 10
    case .areaChart: 11
    case .lineChart, .stepChart: 12
    }
  }

  /// One line that says what the chart draws. It fits the narrowest stage beside the list.
  var summary: String {
    switch self {
    case .meter: "A value against its total on one track, in a tone."
    case .thresholdGauge: "A marker on a track that takes the tone of its band."
    case .barChart: "Labeled bars, scaled to the largest, a tone each."
    case .columnChart: "Columns over short labels, for values in order."
    case .comparisonChart: "Current values as bars, a mark at each baseline."
    case .bulletChart: "A value on a scale, with a mark at its target."
    case .stackedBarChart: "Segments of one bar: shares of a sum or of a total."
    case .sparkline: "One glyph for each sample, from the low to the high."
    case .heatStrip: "Cells that shade with the value, over short labels."
    case .calendarHeatmap: "A cell for each day, in weeks under month names."
    case .lineChart: "Series as lines over shared axes, with a legend."
    case .areaChart: "A line with the area down to its baseline filled."
    case .stepChart: "Levels that hold until the next sample, as steps."
    case .timeline: "Events in order, each with a tone and a detail."
    case .legend: "A key: each label beside the mark of its tone."
    }
  }

  /// The source that builds the chart on the stage, as the screen shows it. `now` is the
  /// reading on the stage.
  ///
  /// Each text is a copy of the lines below the `snippet` comment for its entry in
  /// `GalleryChartView`. A test compares the two, so the code on the screen is the code that
  /// drew the chart.
  var code: String {
    switch self {
    case .meter:
      """
      Meter("Battery", value: now.charge, tone: .success, barWidth: 44)
      Meter("Solar", value: now.solar, total: 12, tone: .warning, barWidth: 44)
      Meter("Wind", value: now.wind, total: 8, tone: .info, barWidth: 44)
      """
    case .thresholdGauge:
      """
      ForEach(now.feeders, id: \\.name) { feeder in
        ThresholdGauge(
          feeder.name, value: feeder.load, total: 120, bands: limits, barWidth: 44)
      }
      """
    case .barChart:
      """
      BarChart(
        "Output by unit (kW)", entries: now.units, barWidth: 30, labelWidth: 11)
      """
    case .columnChart:
      """
      ColumnChart(
        "Energy by hour (kWh)", entries: now.hours, chartHeight: 8, columnWidth: 3)
      """
    case .comparisonChart:
      """
      ComparisonChart(
        "Today against forecast (kWh)", entries: now.sources, barWidth: 28)
      """
    case .bulletChart:
      """
      ForEach(now.goals, id: \\.name) { goal in
        BulletChart(
          goal.name, value: goal.value, target: goal.target, total: goal.limit,
          barWidth: 44)
      }
      """
    case .stackedBarChart:
      """
      StackedBarChart("Supply mix (kW)", entries: now.mix, barWidth: 48)
      StackedBarChart(
        "Share of the 24 kW installed", entries: now.mix, total: 24, barWidth: 48)
      Legend(items: now.mix.map { LegendItem($0.label, tone: $0.tone) })
      """
    case .sparkline:
      """
      Sparkline("Wind speed (m/s)", values: now.windSpeed, tone: .info)
      Sparkline("Irradiance (W/m²)", values: now.irradiance, tone: .warning)
      Sparkline("Frequency (Hz)", values: now.frequency)
      """
    case .heatStrip:
      """
      HeatStrip("Demand per two hours", entries: now.demandBlocks, cellWidth: 3)
      HeatStrip("Solar per two hours", entries: now.solarBlocks, cellWidth: 3)
      """
    case .calendarHeatmap:
      """
      CalendarHeatmap(
        "Solar yield per day (kWh)", days: now.yield, weekStart: .monday,
        calendar: Microgrid.calendar, tone: .warning)
      """
    case .lineChart:
      """
      let series = [
        LineChartSeries("Used", points: now.used, tone: .warning),
        LineChartSeries("Generated", points: now.generated, tone: .success),
      ]
      LineChart("Energy per day (kWh)", series: series, height: 8, width: 52)
        .chartXAxis(.dates(every: .month))
      """
    case .areaChart:
      """
      let surplus = LineChartSeries("Surplus", points: now.surplus, style: .area)
      LineChart("Surplus power (kW)", series: [surplus], height: 8, width: 52)
        .chartXAxis(.values(count: 5))
        .chartYAxis(.values(count: 3))
        .chartBaseline(.zero)
        .chartLegend(.hidden)
      """
    case .stepChart:
      """
      let series = [
        LineChartSeries("Plan", points: now.plan, style: .step, tone: .info),
        LineChartSeries("Actual", points: now.actual, style: .step),
      ]
      LineChart("Battery dispatch (kW)", series: series, height: 8, width: 52)
        .chartLegend(.top)
      """
    case .timeline:
      """
      Timeline(now.events)
      """
    case .legend:
      """
      Legend("Supplying the island", items: now.online)
      Legend(items: Microgrid.states, itemSpacing: 4) {
        Text("State of a feeder").bold()
      }
      """
    }
  }

  /// The lines of ``code`` for a column of `width` cells. A line that is wider is broken
  /// after a comma, and what follows it is indented.
  func codeLines(width: Int) -> [String] {
    code.split(separator: "\n", omittingEmptySubsequences: false).flatMap {
      Self.wrap(String($0), to: width)
    }
  }

  /// The most lines that the code of an entry takes in a column of `width` cells.
  static func codeHeight(width: Int) -> Int {
    allCases.map { $0.codeLines(width: width).count }.max() ?? 0
  }

  private static func wrap(_ line: String, to width: Int) -> [String] {
    let hanging = line.prefix { $0 == " " } + "    "
    var rows: [String] = []
    var rest = line
    while rest.count > width {
      // The last comma that fits, past the indentation of the row.
      let head = rest.prefix(width).dropFirst(hanging.count)
      guard let comma = head.lastIndex(of: ",") else { break }
      rows.append(String(rest[...comma]))
      rest = String(hanging + rest[rest.index(after: comma)...].drop { $0 == " " })
    }
    return rows + [rest]
  }
}
