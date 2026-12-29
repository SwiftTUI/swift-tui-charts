import SwiftTUIViews

/// A compact trend line rendered in terminal cells.
public struct Sparkline<Label: View, Summary: View>: View {
  /// Plot rows, excluding the optional header. Each holds eight levels or five in ASCII.
  public var height: Int
  /// Zero-based sample positions marked by a vertical rule above each mark.
  public var ruleColumns: Set<Int>
  @Environment(\.glyphTier) private var tier
  public var tone: BannerTone
  public var values: [Double]
  private let label: Label
  private let trailing: Summary
  private let accessibilitySummary: String?

  public init(
    values: [Double],
    height: Int = 1,
    ruleColumns: Set<Int> = [],
    tone: BannerTone = .automatic,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.init(
      values: values,
      height: height,
      ruleColumns: ruleColumns,
      tone: tone,
      accessibilitySummary: nil,
      label: label,
      summary: summary
    )
  }

  private init(
    values: [Double],
    height: Int,
    ruleColumns: Set<Int>,
    tone: BannerTone,
    accessibilitySummary: String?,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.height = height
    self.ruleColumns = ruleColumns
    self.tone = tone
    self.values = values
    self.label = label()
    self.trailing = summary()
    self.accessibilitySummary = accessibilitySummary
  }

  public var body: some View {
    // The mark geometry: whether each sample is present, and its level.
    let marks = sparklineMarks(values)

    VStack(alignment: .leading, spacing: 0) {
      chartHeader(label: label, summary: trailing, accessibilitySummary: accessibilitySummary)
      ChartMarks(
        geometry: ChartMarkVector(marks),
        data: values.enumerated().map { index, value in
          ChartDataRecord("Sample \(index + 1)", value: value, id: String(index))
        },
        title: "Sparkline data"
      ) { sample in
        // The samples are a series: a new sample starts on the last sample that stays.
        let drawn = chartDrawnMarks(
          sample, authored: marks, coordinates: 1, entering: .fromStayingMark)

        let rows = sparklineRows(
          marks: drawn ?? marks, height: height, tier: tier, ruleColumns: ruleColumns)
        VStack(alignment: .leading, spacing: 0) {
          ForEach(rows.indices, id: \.self) { row in
            Text(rows[row]).foregroundStyle(metricAccentStyle(for: tone))
          }
        }
      }
    }

  }
}

extension Sparkline where Label == EmptyView, Summary == Text {
  public init(
    values: [Double],
    height: Int = 1,
    ruleColumns: Set<Int> = [],
    tone: BannerTone = .automatic
  ) {
    let summary = sparklineSummaryText(values)
    self.init(
      values: values,
      height: height,
      ruleColumns: ruleColumns,
      tone: tone,
      accessibilitySummary: summary,
      label: { EmptyView() },
      summary: { Text(summary) }
    )
  }
}

extension Sparkline where Label == Text, Summary == Text {
  public init<S: StringProtocol>(
    _ title: S,
    values: [Double],
    height: Int = 1,
    ruleColumns: Set<Int> = [],
    tone: BannerTone = .automatic
  ) {
    let title = String(title)
    let summary = sparklineSummaryText(values)
    self.init(
      values: values,
      height: height,
      ruleColumns: ruleColumns,
      tone: tone,
      accessibilitySummary: chartAccessibilityLabel(title: title, summary: summary),
      label: { Text(title) },
      summary: { Text(summary) }
    )
  }
}
