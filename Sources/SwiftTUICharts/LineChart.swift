import SwiftTUIViews

/// A multi-series continuous plot that supports `.line`, `.area`, and `.step` series styles.
/// Its axis modifiers accept dates or numbers.
public struct LineChart<Label: View, Summary: View>: View {
  public var series: [LineChartSeries]
  public var height: Int
  /// Width of the plot and its y-axis in terminal cells. Defaults to 60, with a minimum of 20.
  public var width: Int?
  public var xAxis: LineChartXAxis
  public var yAxis: LineChartYAxis
  public var legend: LineChartLegendConfig
  public var baseline: LineChartBaseline
  public var markStyle: LineChartMarkStyle = .elbows
  @Environment(\.glyphTier) private var tier
  @Environment(\.terminalAppearance) private var appearance
  @Environment(\.tintStyle) private var tint

  private let label: Label
  private let summary: Summary
  private let accessibilitySummary: String?
  @Environment(\.accessibilityPreferences) private var colorPreferences

  public init(
    series: [LineChartSeries],
    height: Int = 8,
    width: Int? = nil,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.init(
      series: series,
      height: height,
      width: width,
      xAxis: .automatic,
      yAxis: .automatic,
      legend: .bottom,
      baseline: .auto,
      accessibilitySummary: nil,
      label: label,
      summary: summary
    )
  }

  private init(
    series: [LineChartSeries],
    height: Int,
    width: Int?,
    xAxis: LineChartXAxis,
    yAxis: LineChartYAxis,
    legend: LineChartLegendConfig,
    baseline: LineChartBaseline,
    accessibilitySummary: String?,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.series = series
    self.height = height
    self.width = width
    self.xAxis = xAxis
    self.yAxis = yAxis
    self.legend = legend
    self.baseline = baseline
    self.accessibilitySummary = accessibilitySummary
    self.label = label()
    self.summary = summary()
  }

  public var body: some View {
    let palette = ChartPalette(appearance: appearance, tint: tint)
    let effectiveWidth = max(20, width ?? 60)  // assume an 80-col terminal minus padding
    let domain = plotDomain(series: series)
    // The mark geometry: whether each point of each series is present, and its position in
    // the plot. The geometry holds a series under its label.
    let marks = series.map { lineChartMarks(points: $0.points, domain: domain) }
    let keys = lineChartSeriesKeys(series)
    let geometry = ChartKeyedMarkVector(
      Dictionary(
        uniqueKeysWithValues: series.indices.map { (keys[$0], ChartMarkVector(marks[$0])) }))
    let usesSmallMultiples = chartUsesColorCues(colorPreferences) && series.count > 1

    VStack(alignment: .leading, spacing: 0) {
      chartHeader(label: label, summary: summary, accessibilitySummary: accessibilitySummary)
      ChartMarks(
        geometry: geometry,
        data: lineChartData(series, xAxis: xAxis, baseline: baseline),
        title: "LineChart data"
      ) { sample in
        // At rest the plot draws the authored points in their own domain.
        let sampledSeries = lineChartSampledSeries(
          series, authored: marks, keys: keys, sample: sample)

        VStack(alignment: .leading, spacing: 0) {
          if usesSmallMultiples {
            // Small multiples retain a shared scale, labels and all source data
            // when coincident or crossing series cannot be distinguished by hue.
            ForEach(series.indices, id: \.self) { index in
              Text(series[index].label.isEmpty ? "Series \(index + 1)" : series[index].label)
              ChartToneCue(tone: series[index].tone)
              lineChartBody(
                series: [series[index]], height: height, width: effectiveWidth,
                xAxis: xAxis, yAxis: yAxis, legend: .hidden, baseline: baseline,
                tier: tier, markStyle: markStyle, palette: palette, sharedDomain: domain,
                sampledSeries: sampledSeries.map { [$0[index]] })
            }
          } else {
            lineChartBody(
              series: series,
              height: height,
              width: effectiveWidth,
              xAxis: xAxis,
              yAxis: yAxis,
              legend: legend,
              baseline: baseline,
              tier: tier, markStyle: markStyle, palette: palette, sampledSeries: sampledSeries
            )
          }
        }
      }
    }
  }
}

// MARK: - Modifiers

extension LineChart {
  /// Selects the in-cell sampling grid. Basic and ASCII hosts use elbow marks.
  public func chartLineMarkStyle(_ style: LineChartMarkStyle) -> Self {
    var copy = self
    copy.markStyle = style
    return copy
  }

  public func chartXAxis(_ axis: LineChartXAxis) -> Self {
    var copy = self
    copy.xAxis = axis
    return copy
  }
  public func chartYAxis(_ axis: LineChartYAxis) -> Self {
    var copy = self
    copy.yAxis = axis
    return copy
  }
  public func chartLegend(_ config: LineChartLegendConfig) -> Self {
    var copy = self
    copy.legend = config
    return copy
  }
  public func chartBaseline(_ baseline: LineChartBaseline) -> Self {
    var copy = self
    copy.baseline = baseline
    return copy
  }
}

// MARK: - Convenience inits

extension LineChart where Label == EmptyView, Summary == Text {
  public init(
    series: [LineChartSeries],
    height: Int = 8,
    width: Int? = nil
  ) {
    let summary = "\(series.count) series"
    self.init(
      series: series,
      height: height,
      width: width,
      xAxis: .automatic,
      yAxis: .automatic,
      legend: .bottom,
      baseline: .auto,
      accessibilitySummary: summary,
      label: { EmptyView() },
      summary: { Text(summary) }
    )
  }
}

extension LineChart where Label == Text, Summary == Text {
  public init<S: StringProtocol>(
    _ title: S,
    series: [LineChartSeries],
    height: Int = 8,
    width: Int? = nil
  ) {
    let title = String(title)
    let summary = "\(series.count) series"
    self.init(
      series: series,
      height: height,
      width: width,
      xAxis: .automatic,
      yAxis: .automatic,
      legend: .bottom,
      baseline: .auto,
      accessibilitySummary: chartAccessibilityLabel(title: title, summary: summary),
      label: { Text(title) },
      summary: { Text(summary) }
    )
  }
}
