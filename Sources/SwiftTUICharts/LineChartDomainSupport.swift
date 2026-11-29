import SwiftTUIViews

struct LineChartDomain: Equatable, Sendable {
  var x: ClosedRange<Double>
  var y: ClosedRange<Double>
}

/// Computes the combined X and Y ranges across all series.
/// If no series contains points, this function returns `nil`.
func plotDomain(series: [LineChartSeries]) -> LineChartDomain? {
  var minX = Double.infinity
  var maxX = -Double.infinity
  var minY = Double.infinity
  var maxY = -Double.infinity
  var any = false
  for s in series {
    for p in s.points where p.x.isFinite && p.y.isFinite {
      any = true
      if p.x < minX { minX = p.x }
      if p.x > maxX { maxX = p.x }
      if p.y < minY { minY = p.y }
      if p.y > maxY { maxY = p.y }
    }
  }
  guard any else { return nil }
  return LineChartDomain(x: minX...maxX, y: minY...maxY)
}

/// The domain of mark geometry: plot units from 0 through 1 on both axes.
let lineChartUnitDomain = LineChartDomain(x: 0...1, y: 0...1)

/// The mark geometry of one series: three numbers for each point, in point order.
///
/// The first is 1 for a point with finite coordinates and 0 for a gap. The second and third
/// are the position of the point in the plot, from 0 through 1 across and from 0 through 1 up.
/// A point at these plot units in `lineChartUnitDomain` occupies the cell that the authored
/// point occupies in `domain`.
func lineChartMarks(
  points: [LineChartPoint],
  domain: LineChartDomain?
) -> [Double] {
  points.flatMap { point -> [Double] in
    guard let domain, point.x.isFinite, point.y.isFinite else { return [0, 0, 0] }
    // `yCell` puts every point of a flat Y domain in the top row.
    let isFlat = !(domain.y.upperBound > domain.y.lowerBound)
    return [
      1,
      chartUnitFraction(point.x, in: domain.x),
      isFlat ? 1 : chartUnitFraction(point.y, in: domain.y),
    ]
  }
}

/// The points that draw `marks` in `lineChartUnitDomain`. A missing mark is a gap.
func lineChartUnitPoints(
  marks: [Double]
) -> [LineChartPoint] {
  stride(from: 0, to: marks.count - 2, by: 3).map { start in
    marks[start] == 1
      ? LineChartPoint(x: marks[start + 1], y: marks[start + 2])
      : LineChartPoint(x: .nan, y: .nan)
  }
}

/// The series of a line chart with their points at sampled plot positions, or `nil` when the
/// plot draws the authored points.
///
/// `authored` holds the mark geometry of each series, in the layout of `lineChartMarks`. A
/// sample with another number of series belongs to other data, so the plot ignores it. A
/// series whose number of points changed draws its authored points, and the other series
/// keep their samples.
func lineChartSampledSeries(
  _ series: [LineChartSeries],
  authored: [[Double]],
  sample: AnimatableArray<AnimatableArray<Double>>?
) -> [LineChartSeries]? {
  guard let samples = sample?.elements, samples.count == series.count else {
    return nil
  }
  var isSampled = false
  let sampled = series.indices.map { index in
    let marks = chartDrawnMarks(samples[index], authored: authored[index], coordinates: 2)
    isSampled = isSampled || marks != nil
    var plotted = series[index]
    plotted.points = lineChartUnitPoints(marks: marks ?? authored[index])
    return plotted
  }
  return isSampled ? sampled : nil
}

/// Maps a domain X value to a column index in `[0, plotWidth)`.
func xCell(value: Double, domain: ClosedRange<Double>, plotWidth: Int) -> Int {
  guard plotWidth > 0 else { return 0 }
  return chartCellOffset(chartUnitFraction(value, in: domain), maximum: plotWidth - 1)
}

/// Maps a domain Y value to an inverted row index in `[0, plotHeight)`.
/// Thus, row 0 corresponds to the top of the plot.
func yCell(value: Double, domain: ClosedRange<Double>, plotHeight: Int) -> Int {
  guard domain.upperBound > domain.lowerBound, plotHeight > 0 else { return 0 }
  return chartCellOffset(1 - chartUnitFraction(value, in: domain), maximum: plotHeight - 1)
}
