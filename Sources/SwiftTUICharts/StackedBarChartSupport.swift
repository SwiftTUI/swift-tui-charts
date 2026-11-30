import SwiftTUIViews

// Stacked-bar-chart helpers: effective total and summary derivation, the
// largest-remainder width apportionment that distributes a fixed bar width
// across segments, and the stacked track renderer.
//
// Split out of `ChartSupport.swift` so that file is not a catch-all for every
// chart family.

func stackedBarEffectiveTotal(
  _ entries: [BarChartEntry],
  total: Double?
) -> Double {
  max(1, total ?? entries.reduce(0) { $0 + abs($1.value) })
}

func stackedBarSummaryText(
  _ entries: [BarChartEntry],
  total: Double?
) -> String {
  "sum \(metricValueString(stackedBarEffectiveTotal(entries, total: total)))"
}

func stackedBarWidths(
  entries: [BarChartEntry],
  total: Double,
  barWidth: Int
) -> [Int] {
  guard let track = stackedBarTrackShares(entries: entries, total: total) else {
    return Array(repeating: 0, count: entries.count)
  }
  return stackedBarWidths(track, barWidth: max(1, barWidth))
}

/// How the segments of one stacked track divide it.
private struct StackedBarTrackShares {
  /// The share of the track that each entry takes, from 0 through 1.
  var shares: [Double]
  /// Whether each entry has a segment. An entry with a segment gets one cell or more while
  /// cells remain.
  var hasSegment: [Bool]
  /// The share of the track that all segments fill together. The rest stays unfilled.
  var filledShare: Double
}

/// The shares of the authored entries, or `nil` when no entry has a finite, nonzero value.
private func stackedBarTrackShares(
  entries: [BarChartEntry],
  total: Double
) -> StackedBarTrackShares? {
  let rawWeights = entries.map { $0.value.isFinite ? abs($0.value) : 0 }
  guard let scale = rawWeights.max(), scale > 0 else {
    return nil
  }
  let weights = rawWeights.map { $0 / scale }
  let totalWeight = weights.reduce(0, +)
  guard totalWeight > 0 else {
    return nil
  }

  let denominator = max(total.isFinite ? total / scale : totalWeight, totalWeight)
  return StackedBarTrackShares(
    shares: weights.map { $0 / denominator },
    hasSegment: weights.map { $0 > 0 },
    filledShare: totalWeight / denominator
  )
}

/// The shares of a stacked bar chart: the plot units that its mark geometry holds.
struct StackedBarChartShares: Equatable {
  /// The share of the stacked track that each entry takes, in entry order.
  var stacked: [Double]
  /// The share of the stacked track that all entries fill together.
  var filled: Double
  /// The share that each entry takes of a track of its own, in entry order. The chart draws
  /// those tracks for the color-independent accessibility preferences.
  var separate: [Double]

  /// The shares of the authored entries. Every share is from 0 through 1.
  init(entries: [BarChartEntry], total: Double?) {
    let effectiveTotal = stackedBarEffectiveTotal(entries, total: total)
    let track = stackedBarTrackShares(entries: entries, total: effectiveTotal)
    stacked = track?.shares ?? Array(repeating: 0, count: entries.count)
    filled = track?.filledShare ?? 0
    separate = entries.map {
      stackedBarTrackShares(entries: [$0], total: effectiveTotal)?.shares[0] ?? 0
    }
  }

  /// The shares in the mark geometry of `marks`.
  init(marks: [Double]) {
    filled = marks[1]
    let entries = stride(from: 3, to: marks.count - 2, by: 3)
    stacked = entries.map { marks[$0 + 1] }
    separate = entries.map { marks[$0 + 2] }
  }

  /// The mark geometry: marks with two coordinates each. The first mark holds the filled
  /// share. A mark for each entry follows, in entry order, with the stacked share and the
  /// separate share of the entry. An entry keeps its position when the number of entries
  /// changes, so the shares of two data sets match by entry.
  var marks: [Double] {
    [1, filled, 0] + stacked.indices.flatMap { [1, stacked[$0], separate[$0]] }
  }
}

/// Distributes the cells of a track across segments from sampled shares of it.
///
/// `filledShare` is the share of the track that the segments fill together. A spring can
/// carry the shares past their target, so their sum can pass 1. The shares are then scaled
/// to fill the track exactly, and the widths never exceed `barWidth`.
func stackedBarWidths(
  shares: [Double],
  filledShare: Double,
  barWidth: Int
) -> [Int] {
  let confined = shares.map { chartDrawnFraction($0, authored: 0) }
  let sum = confined.reduce(0, +)
  let scaled = sum > 1 ? confined.map { $0 / sum } : confined
  return stackedBarWidths(
    StackedBarTrackShares(
      shares: scaled,
      hasSegment: scaled.map { $0 > 0 },
      filledShare: sum > 1 ? 1 : chartDrawnFraction(filledShare, authored: 0)
    ),
    barWidth: max(1, barWidth)
  )
}

private func stackedBarWidths(
  _ track: StackedBarTrackShares,
  barWidth effectiveBarWidth: Int
) -> [Int] {
  let shares = track.shares
  let hasSegment = track.hasSegment
  var widths = Array(repeating: 0, count: shares.count)
  var remainders: [(index: Int, value: Double)] = []
  var assigned = 0
  let positiveCount = hasSegment.count { $0 }
  let allocatedWidth = max(
    min(positiveCount, effectiveBarWidth),
    chartCellOffset(track.filledShare, maximum: effectiveBarWidth)
  )

  for index in shares.indices {
    let fraction = shares[index]
    let rawWidth = fraction * Double(effectiveBarWidth)
    let baseWidth = chartCellOffset(fraction, maximum: effectiveBarWidth, rounding: .down)
    widths[index] = baseWidth
    assigned += baseWidth
    if hasSegment[index] {
      remainders.append((index, rawWidth - Double(baseWidth)))
    }
  }

  for index in shares.indices
  where hasSegment[index] && widths[index] == 0 && assigned < allocatedWidth {
    widths[index] = 1
    assigned += 1
  }

  if assigned < allocatedWidth {
    for remainder in remainders.sorted(by: { $0.value > $1.value })
    where assigned < allocatedWidth {
      widths[remainder.index] += 1
      assigned += 1
    }
  } else if assigned > allocatedWidth {
    for remainder in remainders.sorted(by: { $0.value < $1.value })
    where assigned > allocatedWidth {
      guard widths[remainder.index] > 0 else {
        continue
      }
      widths[remainder.index] -= 1
      assigned -= 1
    }
  }

  return widths
}

/// Draws one stacked track. At rest the widths of the segments come from the authored
/// entries. While an animation runs, `sampled` replaces them with the widths of sampled
/// shares of the track and of the share that the segments fill together.
@MainActor
@ViewBuilder
func stackedBarTrackView(
  _ entries: [BarChartEntry],
  total: Double,
  barWidth: Int,
  sampled: (shares: [Double], filledShare: Double)? = nil
) -> some View {
  let effectiveBarWidth = max(1, barWidth)
  let widths =
    sampled.map {
      stackedBarWidths(
        shares: $0.shares, filledShare: $0.filledShare, barWidth: effectiveBarWidth)
    }
    ?? stackedBarWidths(
      entries: entries,
      total: total,
      barWidth: effectiveBarWidth
    )
  let assignedWidth = widths.reduce(0, +)

  HStack(alignment: .center, spacing: 0) {
    ForEach(entries.indices, id: \.self) { index in
      let accentStyle =
        entries[index].tone == .automatic
        ? AnyShapeStyle(.tint)
        : metricAccentStyle(for: entries[index].tone)

      if widths[index] > 0 {
        Text(String(repeating: "█", count: widths[index]))
          .foregroundStyle(accentStyle)
      }
    }
    if assignedWidth < effectiveBarWidth {
      Text(String(repeating: "─", count: effectiveBarWidth - assignedWidth))
        .foregroundStyle(.separator)
    }
  }
}
