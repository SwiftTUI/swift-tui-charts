import SwiftTUIViews

/// Normalized distances from the shared axis. Signed and mirrored plots
/// reserve the same scale on each side. A conventional column chart uses
/// the whole height for magnitudes, as before.
struct ColumnPlot {
  let labels: [BarChartEntry]
  let above: [BarChartEntry]
  let below: [BarChartEntry]
  let upperRows: Int
  let lowerRows: Int
  let fractions: [Double]
  let data: [ChartDataRecord]

  init(entries: [BarChartEntry], height: Int, baseline: Double?, mirrored: [BarChartEntry]) {
    let signed = baseline != nil || !mirrored.isEmpty
    let rows = max(signed ? 2 : 1, height)
    lowerRows = signed ? rows / 2 : 0
    upperRows = rows - lowerRows
    if !mirrored.isEmpty {
      labels = entries + mirrored.dropFirst(entries.count)
      above = entries
      below = mirrored
      data =
        entries.map {
          ChartDataRecord(
            $0.label, value: abs($0.value), series: "Above", detail: chartDataTone($0.tone))
        }
        + mirrored.map {
          ChartDataRecord(
            $0.label, value: -abs($0.value), series: "Below", detail: chartDataTone($0.tone))
        }
    } else {
      labels = entries
      above = entries
      below = signed ? entries : []
      data = barChartData(entries)
    }
    if signed {
      let axis = mirrored.isEmpty && baseline?.isFinite == true ? baseline ?? 0 : 0
      // Scaling before subtraction also handles opposite finite extremes.
      let scale = max(
        1, abs(axis), (above + below).map { $0.value.isFinite ? abs($0.value) : 0 }.max() ?? 0)
      func distance(_ entry: BarChartEntry, down: Bool) -> Double {
        guard entry.value.isFinite else { return 0 }
        if !mirrored.isEmpty { return abs(entry.value) / scale }
        let delta = entry.value / scale - axis / scale
        return max(0, down ? -delta : delta)
      }
      let values = above.map { distance($0, down: false) } + below.map { distance($0, down: true) }
      let maximum = max(1 / scale, values.max() ?? 0)
      fractions = values.map { progressFraction(value: $0, total: maximum) }
    } else {
      fractions = barChartFractions(entries)
    }
  }

  func fill(
    index: Int, downward: Bool, sample: [Double], tier: GlyphTier, opaque: Bool
  ) -> SubcellFill {
    // An odd height leaves one spare row above the plot, preserving equal scales.
    let rows = lowerRows > 0 ? lowerRows : upperRows
    let fraction = sample[index + (downward ? above.count : 0)]
    // Preserve the whole-cell ASCII chart's ceil rule for a positive value.
    let length =
      tier == .ascii
      ? Double(columnChartFilledHeight(fraction: fraction, chartHeight: rows))
      : fraction * Double(rows)
    return SubcellFill(
      length: length, anchor: downward ? .top : .bottom,
      tier: tier, opaqueTrack: opaque)
  }
}
