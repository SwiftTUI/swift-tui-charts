import SwiftTUIViews

/// A vertical column chart that compares labeled values.
public struct ColumnChart<Label: View, Summary: View>: View {
  public var entries: [BarChartEntry]
  public var chartHeight: Int
  public var columnWidth: Int
  /// A shared axis for signed values. The default draws magnitudes.
  public var baseline: Double?
  /// A second series hanging below the zero axis. Entries pair by position.
  public var mirrored: [BarChartEntry]
  /// Opaque ink beneath the track enables reversed fractional tips below the axis.
  /// Transparent tracks round downward columns to whole cells.
  public var trackBackground: Color?
  @Environment(\.glyphTier) private var tier
  private let label: Label
  private let summary: Summary
  private let accessibilitySummary: String?

  public init(
    entries: [BarChartEntry],
    chartHeight: Int = 4,
    columnWidth: Int = 2,
    baseline: Double? = nil,
    mirrored: [BarChartEntry] = [],
    trackBackground: Color? = nil,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.init(
      entries: entries,
      chartHeight: chartHeight,
      columnWidth: columnWidth, baseline: baseline, mirrored: mirrored,
      trackBackground: trackBackground,
      accessibilitySummary: nil,
      label: label,
      summary: summary
    )
  }

  private init(
    entries: [BarChartEntry],
    chartHeight: Int,
    columnWidth: Int, baseline: Double?, mirrored: [BarChartEntry], trackBackground: Color?,
    accessibilitySummary: String?,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.entries = entries
    self.chartHeight = chartHeight
    self.columnWidth = columnWidth
    self.baseline = baseline
    self.mirrored = mirrored
    self.trackBackground = trackBackground
    self.label = label()
    self.summary = summary()
    self.accessibilitySummary = accessibilitySummary
  }

  public var body: some View {
    // The mark geometry: the fraction of the chart height that each entry's column reaches.
    let plot = ColumnPlot(
      entries: entries, height: chartHeight, baseline: baseline, mirrored: mirrored)
    let marks = chartMarks(fractions: plot.fractions)

    VStack(alignment: .leading, spacing: 0) {
      chartHeader(label: label, summary: summary, accessibilitySummary: accessibilitySummary)
      ChartMarks(
        geometry: ChartMarkVector(marks), data: plot.data, title: "ColumnChart data"
      ) { sample in
        VStack(alignment: .leading, spacing: 0) {
          columnChartBody(
            plot: plot,
            fractions: chartFractions(
              marks: chartDrawnMarks(sample, authored: marks, coordinates: 1) ?? marks),
            columnWidth: columnWidth, tier: tier, background: trackBackground
          )
        }
      }
    }
  }
}

extension ColumnChart where Label == EmptyView, Summary == Text {
  public init(
    entries: [BarChartEntry],
    chartHeight: Int = 4,
    columnWidth: Int = 2,
    baseline: Double? = nil,
    mirrored: [BarChartEntry] = [],
    trackBackground: Color? = nil
  ) {
    let summary = columnChartSummaryText(entries + mirrored)
    self.init(
      entries: entries,
      chartHeight: chartHeight,
      columnWidth: columnWidth, baseline: baseline, mirrored: mirrored,
      trackBackground: trackBackground,
      accessibilitySummary: summary,
      label: { EmptyView() },
      summary: { Text(summary) }
    )
  }
}

extension ColumnChart where Label == Text, Summary == Text {
  public init<S: StringProtocol>(
    _ title: S,
    entries: [BarChartEntry],
    chartHeight: Int = 4,
    columnWidth: Int = 2,
    baseline: Double? = nil,
    mirrored: [BarChartEntry] = [],
    trackBackground: Color? = nil
  ) {
    let title = String(title)
    let summary = columnChartSummaryText(entries + mirrored)
    self.init(
      entries: entries,
      chartHeight: chartHeight,
      columnWidth: columnWidth, baseline: baseline, mirrored: mirrored,
      trackBackground: trackBackground,
      accessibilitySummary: chartAccessibilityLabel(title: title, summary: summary),
      label: { Text(title) },
      summary: { Text(summary) }
    )
  }
}
