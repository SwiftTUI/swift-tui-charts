import SwiftTUIViews

// Bullet-chart helpers: the target summary string and the segmented track
// renderer that marks the target position with a diamond glyph.
//
// Split out of `ChartSupport.swift` so that file is not a catch-all for every
// chart family.

func bulletChartSummaryText(
  target: Double
) -> String {
  "t \(metricValueString(target))"
}

@MainActor
@ViewBuilder
func bulletChartTrackView(
  valueFraction: Double,
  targetFraction: Double,
  barWidth: Int,
  accentStyle: AnyShapeStyle,
  tier: GlyphTier
) -> some View {
  markedTrack(
    fraction: valueFraction, target: targetFraction, width: barWidth, tier: tier,
    accent: accentStyle, marker: AnyShapeStyle(.warning))
}
