import SwiftTUIViews

/// A horizontal bar chart that compares labeled values.
public struct BarChart<Label: View, Summary: View>: View {
  public var entries: [BarChartEntry]
  public var barWidth: Int
  public var labelWidth: Int
  private let label: Label
  private let summary: Summary
  private let accessibilitySummary: String?
  @Environment(\.glyphTier) private var tier

  public init(
    entries: [BarChartEntry],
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
    entries: [BarChartEntry],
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
    // The mark geometry: the filled fraction of each entry's track.
    let marks = chartMarks(fractions: barChartFractions(entries))

    VStack(alignment: .leading, spacing: 0) {
      chartHeader(label: label, summary: summary, accessibilitySummary: accessibilitySummary)
      ChartMarks(
        geometry: ChartMarkVector(marks), data: barChartData(entries), title: "BarChart data"
      ) { sample in
        let fractions = chartFractions(
          marks: chartDrawnMarks(sample, authored: marks, coordinates: 1) ?? marks)

        VStack(alignment: .leading, spacing: 0) {
          ForEach(entries.indices, id: \.self) { index in
            barChartRow(
              entries[index],
              fraction: fractions[index],
              barWidth: barWidth,
              labelWidth: labelWidth, tier: tier
            )
          }
        }
      }
    }
  }
}

extension BarChart where Label == EmptyView, Summary == Text {
  public init(
    entries: [BarChartEntry],
    barWidth: Int = 12,
    labelWidth: Int = 8
  ) {
    let summary = barChartSummaryText(entries)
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

extension BarChart where Label == Text, Summary == Text {
  public init<S: StringProtocol>(
    _ title: S,
    entries: [BarChartEntry],
    barWidth: Int = 12,
    labelWidth: Int = 8
  ) {
    let title = String(title)
    let summary = barChartSummaryText(entries)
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
