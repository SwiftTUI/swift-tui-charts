import SwiftTUIViews

// Chart-local metric formatting helpers.
//
// These intentionally mirror the private formatting behavior of the
// framework's built-in metric controls (`ProgressView`, `Gauge`) so chart
// summaries and tracks render identically alongside them, without the chart
// library reaching into package-only framework internals.

func progressFraction(
  value: Double,
  total: Double
) -> Double {
  guard value.isFinite, total.isFinite else { return 0 }
  guard total > 0 else {
    return value > 0 ? 1 : 0
  }

  if value <= 0 { return 0 }
  if value >= total { return 1 }
  return value / total
}

func metricValueString(
  _ value: Double
) -> String {
  if value.isNaN || value.isInfinite {
    return "0"
  }

  let rounded = value.rounded()
  if abs(rounded - value) < 0.000_1 {
    return Int(exactly: rounded).map(String.init) ?? String(value)
  }

  let scaled = (value * 10).rounded() / 10
  let sign = scaled < 0 ? "-" : ""
  let absolute = abs(scaled)
  guard let whole = Int(exactly: absolute.rounded(.towardZero)),
    let tenths = Int(exactly: (absolute * 10).rounded())
  else { return String(value) }
  let fractional = tenths % 10
  return "\(sign)\(whole).\(fractional)"
}

func progressSummaryText(
  value: Double,
  total: Double
) -> String {
  "\(metricValueString(value))/\(metricValueString(total))"
}

func meterSummaryText(
  value: Double,
  total: Double
) -> String {
  let percentage = Int((progressFraction(value: value, total: total) * 100).rounded())
  return "\(percentage)%"
}

func metricFill(_ fraction: Double, width: Int, tier: GlyphTier) -> SubcellFill {
  let extent = chartDrawnFraction(fraction, authored: 0) * Double(max(1, width))
  return SubcellFill(length: extent, tier: tier)
}

func metricTrackString(
  fraction: Double,
  barWidth: Int,
  tier: GlyphTier = .standard
) -> (filled: String, empty: String) {
  let fill = metricFill(fraction, width: barWidth, tier: tier)
  return (
    filled: String(fill.map(\.glyph)),
    empty: String(repeating: tier == .ascii ? "-" : "─", count: max(1, barWidth) - fill.count)
  )
}

/// The marker describes whether the value has reached the target, independent
/// of which eighth of the shared cell the bar happens to cover.
@MainActor
func markedTrack(
  fraction: Double, target: Double, width: Int, tier: GlyphTier,
  accent: AnyShapeStyle, marker: AnyShapeStyle
) -> some View {
  let count = max(1, width)
  let fill = metricFill(fraction, width: count, tier: tier)
  let targetIndex = chartCellOffset(target, maximum: count - 1)
  let reached = fraction >= target
  return HStack(alignment: .center, spacing: 0) {
    ForEach(0..<count, id: \.self) { index in
      if index == targetIndex {
        Text(tier < .standard ? (reached ? "*" : "o") : (reached ? "◆" : "◇"))
          .foregroundStyle(marker)
      } else if index < fill.count {
        Text(String(fill[index].glyph)).foregroundStyle(accent)
      } else {
        Text(tier == .ascii ? "-" : "─").foregroundStyle(.separator)
      }
    }
  }
}
