import SwiftTUIViews

// Shared chart helpers and the timeline/legend renderers live in
// `ChartCommonSupport.swift`. Per-family helpers live in their own
// `*ChartSupport.swift` files. This file retains the bar, column, and
// heat-strip helpers.

// Bullet-chart helpers live in `BulletChartSupport.swift`.

func barChartSummaryText(
  _ entries: [BarChartEntry]
) -> String {
  guard let maximum = entries.map({ abs($0.value) }).max() else {
    return "max 0"
  }

  return "max \(metricValueString(maximum))"
}

// Comparison-chart helpers live in `ComparisonChartSupport.swift`.

// Stacked-bar-chart helpers live in `StackedBarChartSupport.swift`.

func columnChartSummaryText(
  _ entries: [BarChartEntry]
) -> String {
  barChartSummaryText(entries)
}

// Threshold-gauge helpers live in `ThresholdGaugeSupport.swift`.

func heatStripSummaryText(
  _ entries: [BarChartEntry]
) -> String {
  guard let maximum = entries.map({ abs($0.value) }).max() else {
    return "0 cells"
  }

  return "hi \(metricValueString(maximum))"
}

/// The fraction of the largest magnitude that each entry reaches, from 0 through 1. A bar
/// chart, a column chart and a heat strip draw their entries from these fractions.
func barChartFractions(
  _ entries: [BarChartEntry]
) -> [Double] {
  let maximumValue = max(1, entries.map { abs($0.value) }.max() ?? 1)
  return entries.map { progressFraction(value: abs($0.value), total: maximumValue) }
}

func columnChartFilledHeight(
  value: Double,
  maximumValue: Double,
  chartHeight: Int
) -> Int {
  guard maximumValue > 0 else {
    return 0
  }

  return columnChartFilledHeight(
    fraction: progressFraction(value: abs(value), total: maximumValue),
    chartHeight: chartHeight
  )
}

/// The number of filled rows for a column that reaches `fraction` of the chart height.
/// A positive fraction fills one row or more.
func columnChartFilledHeight(
  fraction: Double,
  chartHeight: Int
) -> Int {
  guard chartHeight > 0 else {
    return 0
  }

  return chartCellOffset(fraction, maximum: chartHeight, rounding: .awayFromZero)
}

@MainActor
@ViewBuilder
func columnChartBody(
  plot: ColumnPlot, fractions: [Double], columnWidth: Int, tier: GlyphTier, background: Color?
) -> some View {
  let width = max(1, columnWidth)
  let upper = plot.above.indices.map {
    plot.fill(index: $0, downward: false, sample: fractions, tier: tier, opaque: false)
  }
  let lower = plot.below.indices.map {
    plot.fill(
      index: $0, downward: true, sample: fractions, tier: tier, opaque: background?.alpha == 1)
  }
  VStack(alignment: .leading, spacing: 0) {
    ForEach(0..<(plot.upperRows + plot.lowerRows), id: \.self) { row in
      let down = row >= plot.upperRows
      let offset = down ? row - plot.upperRows : plot.upperRows - 1 - row
      let fills = down ? lower : upper
      let entries = down ? plot.below : plot.above
      HStack(alignment: .center, spacing: 1) {
        ForEach(plot.labels.indices, id: \.self) { index in
          let cell = index < fills.count && offset < fills[index].count ? fills[index][offset] : nil
          let tone = index < entries.count ? entries[index].tone : .automatic
          let text = Text(String(repeating: String(cell?.glyph ?? " "), count: width))
            .foregroundStyle(metricAccentStyle(for: tone))
            .reverse(cell?.reverse == true)
          if let background {
            text.cellBackground(background)
          } else {
            text
          }
        }
      }
    }
    HStack(alignment: .center, spacing: 1) {
      ForEach(plot.labels.indices, id: \.self) { index in
        Text(String(plot.labels[index].label.prefix(width)))
          .lineLimit(1)
          .foregroundStyle(.foreground)
          .frame(width: width, height: 1, alignment: .center)
      }
    }
  }
}

/// Maps an intensity fraction from 0 through 1 to the canonical 4-step ramp glyph.
/// Returns `"░"` for < 0.25, `"▒"` for < 0.5, `"▓"` for < 0.75, `"█"` otherwise.
func intensityRampGlyph(fraction: Double) -> String {
  switch fraction {
  case ..<0.25: return "░"
  case ..<0.5: return "▒"
  case ..<0.75: return "▓"
  default: return "█"
  }
}

func heatStripGlyph(
  value: Double,
  maximumValue: Double
) -> String {
  guard maximumValue > 0 else {
    return " "
  }

  return heatStripGlyph(fraction: progressFraction(value: abs(value), total: maximumValue))
}

/// The glyph for a cell at `fraction` of the largest magnitude. A cell at 0 is blank.
func heatStripGlyph(
  fraction: Double
) -> String {
  if fraction == 0 {
    return " "
  }
  return intensityRampGlyph(fraction: fraction)
}

@MainActor
@ViewBuilder
func heatStripBody(
  rendering: HeatmapRendering,
  entries: [BarChartEntry],
  fractions: [Double],
  cellWidth: Int
) -> some View {
  let width = max(1, cellWidth)
  let starts = Array(stride(from: 0, to: entries.count, by: rendering.stride))
  VStack(alignment: .leading, spacing: 0) {
    HStack(alignment: .center, spacing: 1) {
      ForEach(starts, id: \.self) { index in
        if rendering.palette != nil {
          let bottom =
            rendering.paired && index + 1 < entries.count
            ? rendering.color(fractions[index + 1], tone: entries[index + 1].tone) : nil
          rendering.cell(
            top: rendering.color(fractions[index], tone: entries[index].tone),
            bottom: bottom, width: width)
        } else {
          Text(String(repeating: heatStripGlyph(fraction: fractions[index]), count: width))
            .foregroundStyle(metricAccentStyle(for: entries[index].tone))
        }
      }
    }
    // A paired strip retains both labels, in the same order as the colors.
    ForEach(0..<rendering.stride, id: \.self) { offset in
      HStack(alignment: .center, spacing: 1) {
        ForEach(starts, id: \.self) { start in
          let index = start + offset
          let label = index < entries.count ? entries[index].label : ""
          Text(String(label.prefix(width)))
            .lineLimit(1)
            .foregroundStyle(.foreground)
            .frame(width: width, height: 1, alignment: .center)
        }
      }
    }
  }
}

@MainActor
@ViewBuilder
func barChartRow(
  _ entry: BarChartEntry,
  fraction: Double,
  barWidth: Int,
  labelWidth: Int, tier: GlyphTier
) -> some View {
  let track = metricTrackString(
    fraction: fraction,
    barWidth: barWidth, tier: tier
  )
  let accentStyle =
    entry.tone == .automatic
    ? AnyShapeStyle(.tint)
    : metricAccentStyle(for: entry.tone)

  HStack(alignment: .center, spacing: 1) {
    Text(entry.label)
      .lineLimit(1)
      .truncationMode(.tail)
      .foregroundStyle(.foreground)
      .frame(width: max(1, labelWidth), height: 1, alignment: .leading)
    HStack(alignment: .center, spacing: 0) {
      Text(track.filled)
        .foregroundStyle(accentStyle)
      Text(track.empty)
        .foregroundStyle(.separator)
    }
    Text(metricValueString(entry.value))
      .foregroundStyle(.separator)
    ChartToneCue(tone: entry.tone)
  }
}
