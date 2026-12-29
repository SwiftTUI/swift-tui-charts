import SwiftTUIViews

/// A chart that shows current values against baselines.
public struct ComparisonChart<Label: View, Summary: View>: View {
  public var entries: [ComparisonEntry]
  public var barWidth: Int
  public var labelWidth: Int
  private let label: Label
  private let summary: Summary
  private let accessibilitySummary: String?
  @Environment(\.glyphTier) private var tier

  public init(
    entries: [ComparisonEntry],
    barWidth: Int = 12,
    labelWidth: Int = 8,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.init(
      entries: entries,
      barWidth: barWidth,
      labelWidth: labelWidth,
      accessibilitySummary: nil,
      label: label,
      summary: summary
    )
  }

  private init(
    entries: [ComparisonEntry],
    barWidth: Int,
    labelWidth: Int,
    accessibilitySummary: String?,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.entries = entries
    self.barWidth = barWidth
    self.labelWidth = labelWidth
    self.label = label()
    self.summary = summary()
    self.accessibilitySummary = accessibilitySummary
  }

  public var body: some View {
    // The mark geometry: the filled fraction and the baseline position of each entry's track.
    let marks = comparisonChartMarks(entries)

    VStack(alignment: .leading, spacing: 0) {
      chartHeader(label: label, summary: summary, accessibilitySummary: accessibilitySummary)
      ChartMarks(
        geometry: ChartMarkVector(marks), data: comparisonChartData(entries),
        title: "ComparisonChart data"
      ) { sample in
        let drawn = chartDrawnMarks(sample, authored: marks, coordinates: 2) ?? marks

        VStack(alignment: .leading, spacing: 0) {
          ForEach(entries.indices, id: \.self) { index in
            comparisonChartRow(
              entries[index],
              currentFraction: drawn[3 * index + 1],
              baselineFraction: drawn[3 * index + 2],
              barWidth: barWidth,
              labelWidth: labelWidth, tier: tier
            )
          }
        }
      }
    }
  }
}

extension ComparisonChart where Label == EmptyView, Summary == Text {
  public init(
    entries: [ComparisonEntry],
    barWidth: Int = 12,
    labelWidth: Int = 8
  ) {
    let summary = comparisonChartSummaryText(entries)
    self.init(
      entries: entries,
      barWidth: barWidth,
      labelWidth: labelWidth,
      accessibilitySummary: summary,
      label: { EmptyView() },
      summary: { Text(summary) }
    )
  }
}

extension ComparisonChart where Label == Text, Summary == Text {
  public init<S: StringProtocol>(
    _ title: S,
    entries: [ComparisonEntry],
    barWidth: Int = 12,
    labelWidth: Int = 8
  ) {
    let title = String(title)
    let summary = comparisonChartSummaryText(entries)
    self.init(
      entries: entries,
      barWidth: barWidth,
      labelWidth: labelWidth,
      accessibilitySummary: chartAccessibilityLabel(title: title, summary: summary),
      label: { Text(title) },
      summary: { Text(summary) }
    )
  }
}
