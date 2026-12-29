import SwiftTUIViews

/// A stacked bar chart for segmented totals.
public struct StackedBarChart<Label: View, Summary: View>: View {
  public var entries: [BarChartEntry]
  public var total: Double?
  public var barWidth: Int
  private let label: Label
  private let summary: Summary
  private let accessibilitySummary: String?
  @Environment(\.terminalAppearance) private var appearance
  @Environment(\.tintStyle) private var tint
  @Environment(\.glyphTier) private var tier
  @Environment(\.accessibilityPreferences) private var colorPreferences

  public init(
    entries: [BarChartEntry],
    total: Double? = nil,
    barWidth: Int = 16,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.init(
      entries: entries,
      total: total,
      barWidth: barWidth,
      accessibilitySummary: nil,
      label: label,
      summary: summary
    )
  }

  private init(
    entries: [BarChartEntry],
    total: Double?,
    barWidth: Int,
    accessibilitySummary: String?,
    @ViewBuilder label: () -> Label,
    @ViewBuilder summary: () -> Summary
  ) {
    self.entries = entries
    self.total = total
    self.barWidth = barWidth
    self.label = label()
    self.summary = summary()
    self.accessibilitySummary = accessibilitySummary
  }

  public var body: some View {
    let palette = ChartPalette(appearance: appearance, tint: tint)
    let effectiveTotal = stackedBarEffectiveTotal(entries, total: total)
    // The mark geometry: the shares of the stacked track, then the share that each entry
    // takes of a track of its own.
    let marks = StackedBarChartShares(entries: entries, total: total).marks
    let usesColorCues = chartUsesColorCues(colorPreferences)

    VStack(alignment: .leading, spacing: 0) {
      chartHeader(label: label, summary: summary, accessibilitySummary: accessibilitySummary)
      ChartMarks(
        geometry: ChartMarkVector(marks),
        data: barChartData(entries) + [.init("Displayed total", value: effectiveTotal)],
        title: "StackedBarChart data"
      ) { sample in
        // At rest the tracks draw from the authored entries. The segments share their track,
        // so the segment of a new entry grows from nothing while the others make room.
        let sampled = chartDrawnMarks(sample, authored: marks, coordinates: 2, entering: .fromZero)
          .map(StackedBarChartShares.init(marks:))

        VStack(alignment: .leading, spacing: 0) {
          if usesColorCues {
            // A labeled row per segment preserves arbitrarily many categories;
            // a repeating finite symbol palette would make larger sets ambiguous.
            ForEach(entries.indices, id: \.self) { index in
              Text("\(entries[index].label): \(metricValueString(entries[index].value))")
              ChartToneCue(tone: entries[index].tone)
              // A segment alone in its track fills the share that it takes.
              stackedBarTrackView(
                [entries[index]], total: effectiveTotal, barWidth: barWidth, tier: tier,
                palette: palette,
                sampled: sampled.map {
                  (shares: [$0.separate[index]], filledShare: $0.separate[index])
                })
            }
          } else {
            stackedBarTrackView(
              entries, total: effectiveTotal, barWidth: barWidth, tier: tier, palette: palette,
              sampled: sampled.map { (shares: $0.stacked, filledShare: $0.filled) })
          }
        }
      }
    }
  }
}

extension StackedBarChart where Label == EmptyView, Summary == Text {
  public init(
    entries: [BarChartEntry],
    total: Double? = nil,
    barWidth: Int = 16
  ) {
    let summary = stackedBarSummaryText(entries, total: total)
    self.init(
      entries: entries,
      total: total,
      barWidth: barWidth,
      accessibilitySummary: summary,
      label: { EmptyView() },
      summary: { Text(summary) }
    )
  }
}

extension StackedBarChart where Label == Text, Summary == Text {
  public init<S: StringProtocol>(
    _ title: S,
    entries: [BarChartEntry],
    total: Double? = nil,
    barWidth: Int = 16
  ) {
    let title = String(title)
    let summary = stackedBarSummaryText(entries, total: total)
    self.init(
      entries: entries,
      total: total,
      barWidth: barWidth,
      accessibilitySummary: chartAccessibilityLabel(title: title, summary: summary),
      label: { Text(title) },
      summary: { Text(summary) }
    )
  }
}
