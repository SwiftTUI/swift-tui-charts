import SwiftTUIViews

/// Semantic tone used by chart banners, badges, and accent surfaces.
public struct BannerTone: Hashable, Sendable {
  private let rawValue: String

  private init(_ rawValue: String) {
    self.rawValue = rawValue
  }

  public static let automatic = Self("automatic")
  public static let info = Self("info")
  public static let success = Self("success")
  public static let warning = Self("warning")
  public static let critical = Self("critical")
}

func metricAccentStyle(
  for tone: BannerTone
) -> AnyShapeStyle {
  toneAccentStyle(for: tone)
}

func sparklineGlyphString(
  _ values: [Double]
) -> String {
  sparklineGlyphString(marks: sparklineMarks(values))
}

private let sparklineGlyphs = Array("▁▂▃▄▅▆▇█")

/// The mark geometry of a sparkline: two numbers for each sample, in sample order.
///
/// The first is 1 for a finite sample and 0 for a gap. The second is the level of the sample
/// between the lowest and the highest finite sample, from 0 through 1. A series with one
/// distinct finite value draws at the middle level.
func sparklineMarks(
  _ values: [Double]
) -> [Double] {
  let finite = values.filter(\.isFinite)
  let minimum = finite.min() ?? 0
  let maximum = finite.max() ?? 0
  // The level whose glyph is the middle one, `▄`.
  let flatLevel = 3 / Double(sparklineGlyphs.count - 1)
  return values.flatMap { value -> [Double] in
    guard value.isFinite else { return [0, 0] }
    guard maximum > minimum else { return [1, flatLevel] }
    return [1, chartUnitFraction(value, in: minimum...maximum)]
  }
}

/// Draws sparkline marks in the layout of `sparklineMarks(_:)`. No marks draw as `[]`.
func sparklineGlyphString(
  marks: [Double]
) -> String {
  guard !marks.isEmpty else {
    return "[]"
  }

  return stride(from: 0, to: marks.count - 1, by: 2).map { start in
    guard marks[start] == 1 else { return " " }
    let index = chartCellOffset(marks[start + 1], maximum: sparklineGlyphs.count - 1)
    return String(sparklineGlyphs[index])
  }.joined()
}

func sparklineSummaryText(
  _ values: [Double]
) -> String {
  let finite = values.filter(\.isFinite)
  guard let minimum = finite.min(), let maximum = finite.max() else {
    return "no data"
  }

  return "lo \(metricValueString(minimum)) hi \(metricValueString(maximum))"
}

func trendTone(
  value: Double,
  preferred: BannerTone
) -> BannerTone {
  guard preferred == .automatic else {
    return preferred
  }

  if value > 0 {
    return .success
  }
  if value < 0 {
    return .warning
  }
  return .info
}

private func toneAccentStyle(
  for tone: BannerTone
) -> AnyShapeStyle {
  switch tone {
  case .success:
    return AnyShapeStyle(.success)
  case .warning:
    return AnyShapeStyle(.warning)
  case .critical:
    return AnyShapeStyle(.warning)
  case .info:
    return AnyShapeStyle(.info)
  default:
    return AnyShapeStyle(.tint)
  }
}
