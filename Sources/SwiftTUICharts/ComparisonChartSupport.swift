import SwiftTUIViews

// Comparison-chart helpers: maximum-value and summary derivation, automatic
// trend tone, the current-vs-baseline track renderer, and the labelled row.
//
// Split out of `ChartSupport.swift` so that file is not a catch-all for every
// chart family.

func comparisonChartMaximumValue(
  _ entries: [ComparisonEntry]
) -> Double {
  max(
    1,
    entries.map { entry in
      entry.total ?? max(abs(entry.current), abs(entry.baseline))
    }.max() ?? 1
  )
}

func comparisonChartSummaryText(
  _ entries: [ComparisonEntry]
) -> String {
  "max \(metricValueString(comparisonChartMaximumValue(entries)))"
}

func comparisonEntryTone(
  _ entry: ComparisonEntry
) -> BannerTone {
  guard entry.tone == .automatic else {
    return entry.tone
  }

  return trendTone(value: entry.current - entry.baseline, preferred: .automatic)
}

/// The mark geometry of a comparison chart: three numbers for each entry, in entry order.
///
/// The first is 1, because every entry has a track. The second is the filled fraction of the
/// track for the current value. The third is the position of the baseline marker along the
/// track. Both are from 0 through 1.
func comparisonChartMarks(
  _ entries: [ComparisonEntry]
) -> [Double] {
  let maximumValue = comparisonChartMaximumValue(entries)
  return entries.flatMap { entry in
    let effectiveTotal = max(1, entry.total ?? maximumValue)
    return [
      1,
      progressFraction(value: abs(entry.current), total: effectiveTotal),
      progressFraction(value: abs(entry.baseline), total: effectiveTotal),
    ]
  }
}

@MainActor
@ViewBuilder
func comparisonTrackView(
  currentFraction: Double,
  baselineFraction: Double,
  barWidth: Int,
  tone: BannerTone
) -> some View {
  let segmentCount = max(1, barWidth)
  let currentCount = chartCellOffset(currentFraction, maximum: segmentCount)
  let baselineIndex = chartCellOffset(baselineFraction, maximum: segmentCount - 1)
  let accentStyle = metricAccentStyle(for: tone)

  HStack(alignment: .center, spacing: 0) {
    ForEach(0..<segmentCount, id: \.self) { index in
      if index == baselineIndex {
        Text(index < currentCount ? "◆" : "◇")
          .foregroundStyle(.info)
      } else if index < currentCount {
        Text("█")
          .foregroundStyle(accentStyle)
      } else {
        Text("─")
          .foregroundStyle(.separator)
      }
    }
  }
}

@MainActor
@ViewBuilder
func comparisonChartRow(
  _ entry: ComparisonEntry,
  currentFraction: Double,
  baselineFraction: Double,
  barWidth: Int,
  labelWidth: Int
) -> some View {
  let tone = comparisonEntryTone(entry)

  HStack(alignment: .center, spacing: 1) {
    Text(entry.label)
      .lineLimit(1)
      .truncationMode(.tail)
      .foregroundStyle(.foreground)
      .frame(width: max(1, labelWidth), height: 1, alignment: .leading)
    comparisonTrackView(
      currentFraction: currentFraction,
      baselineFraction: baselineFraction,
      barWidth: barWidth,
      tone: tone
    )
    Text("\(metricValueString(entry.current))/\(metricValueString(entry.baseline))")
      .foregroundStyle(.separator)
  }
}
