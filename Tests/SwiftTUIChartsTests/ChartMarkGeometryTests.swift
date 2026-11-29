import Foundation
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import SwiftTUICharts

// The pure half of chart animation: the mark geometry of authored data, and what a chart
// draws for a sample of it. `ChartDataAnimationTests` drives the same code on the run loop.
@MainActor
@Suite("Chart mark geometry")
struct ChartMarkGeometryTests {
  // MARK: - ChartMarks

  @Test("ChartMarks returns the authored geometry and keeps a sample apart from it")
  func chartMarksKeepsAuthoredGeometry() {
    var marks = ChartMarks(geometry: 0.25, data: [], title: "Data") { sample in
      Text(sample.map { "sample \($0)" } ?? "at rest")
    }
    #expect(marks.animatableData == 0.25)
    #expect(chartLines(marks) == ["at rest"])

    // The framework writes the geometry of a frame. The target it reads stays the authored one.
    marks.animatableData = 0.75
    #expect(marks.animatableData == 0.25)
    #expect(chartLines(marks) == ["sample 0.75"])
  }

  // MARK: - What a chart draws for a sample

  @Test("A drawn fraction is the sample confined to the unit range")
  func drawnFraction() {
    #expect(chartDrawnFraction(nil, authored: 0.4) == 0.4)
    #expect(chartDrawnFraction(0.7, authored: 0.4) == 0.7)
    // A spring passes its target on both sides.
    #expect(chartDrawnFraction(1.3, authored: 0.4) == 1)
    #expect(chartDrawnFraction(-0.2, authored: 0.4) == 0)
    for sample in [Double.nan, .infinity, -.infinity] {
      #expect(chartDrawnFraction(sample, authored: 0.4) == 0.4)
    }
  }

  @Test("Drawn marks are the sample for marks present on both sides, confined to the plot")
  func drawnMarks() {
    let authored: [Double] = [1, 0.2, 1, 0.8]
    #expect(chartDrawnMarks(nil, authored: authored, coordinates: 1) == nil)
    #expect(chartDrawnMarks(.init(authored), authored: authored, coordinates: 1) == nil)
    #expect(
      chartDrawnMarks(.init([1, 0.5, 1, 0.6]), authored: authored, coordinates: 1)
        == [1, 0.5, 1, 0.6])
    #expect(
      chartDrawnMarks(.init([1, 1.4, 1, -0.3]), authored: authored, coordinates: 1)
        == [1, 1, 1, 0])
    #expect(
      chartDrawnMarks(.init([1, .nan, 1, 0.6]), authored: authored, coordinates: 1)
        == [1, 0.2, 1, 0.6])
    // Two coordinates for each mark.
    #expect(
      chartDrawnMarks(
        .init([1, 0.5, 2, 1, -1, 0.5]), authored: [1, 0, 0, 1, 1, 1], coordinates: 2)
        == [1, 0.5, 1, 1, 0, 0.5])
  }

  @Test("A sample with another number of marks is ignored")
  func drawnMarksOfAnotherLength() {
    let authored: [Double] = [1, 0.2, 1, 0.8]
    #expect(chartDrawnMarks(.init([1, 0.5]), authored: authored, coordinates: 1) == nil)
    #expect(
      chartDrawnMarks(.init([1, 0.5, 1, 0.6, 1, 0.9]), authored: authored, coordinates: 1) == nil)
    #expect(chartDrawnMarks(.init([]), authored: authored, coordinates: 1) == nil)
    // Geometry that is not in the layout of its marks draws as authored.
    #expect(chartDrawnMarks(.init([1, 0.5, 1]), authored: [1, 0.2, 1], coordinates: 1) == nil)
  }

  @Test("A mark that is missing before or after a change does not interpolate")
  func drawnMarksWithMissingMarks() {
    // The second mark is missing in the authored data: it stays missing.
    #expect(
      chartDrawnMarks(.init([1, 0.5, 0.4, 0.3]), authored: [1, 0.2, 0, 0], coordinates: 1)
        == [1, 0.5, 0, 0])
    // The second mark was missing before: its presence is between 0 and 1, and it draws at its
    // authored fraction at once.
    #expect(
      chartDrawnMarks(.init([1, 0.5, 0.4, 0.3]), authored: [1, 0.2, 1, 0.8], coordinates: 1)
        == [1, 0.5, 1, 0.8])
    // A spring carries the presence of such a mark past 1. It still draws as authored.
    #expect(
      chartDrawnMarks(.init([1, 0.5, 1.1, 0.9]), authored: [1, 0.2, 1, 0.8], coordinates: 1)
        == [1, 0.5, 1, 0.8])
    // Marks that replace no marks: `AnimatableArray` scales them up from its zero, the empty
    // array, so every presence is below 1 and nothing moves.
    #expect(
      chartDrawnMarks(.init([0.5, 0.1, 0.5, 0.4]), authored: [1, 0.2, 1, 0.8], coordinates: 1)
        == nil)
  }

  // MARK: - The geometry of authored data

  @Test("Bar, column and heat strip entries have the fraction of the largest magnitude")
  func barFractions() {
    #expect(barChartFractions([.init("a", value: 2), .init("b", value: -8)]) == [0.25, 1])
    #expect(barChartFractions([]) == [])
    // Values below 1 are fractions of 1.
    #expect(barChartFractions([.init("a", value: 0.5)]) == [0.5])
    #expect(chartMarks(fractions: [0.25, 1]) == [1, 0.25, 1, 1])
    #expect(chartFractions(marks: [1, 0.25, 1, 1]) == [0.25, 1])
  }

  @Test("Comparison marks hold the current fraction and the baseline position of each entry")
  func comparisonMarks() {
    #expect(
      comparisonChartMarks([
        .init("a", current: 2, baseline: 8), .init("b", current: -4, baseline: 1, total: 4),
      ]) == [1, 0.25, 1, 1, 1, 0.25])
  }

  @Test("Stacked marks hold the shares of the stacked track and of each entry's own track")
  func stackedShares() {
    let entries: [BarChartEntry] = [.init("a", value: 4), .init("b", value: 12)]
    let fitted = StackedBarChartShares(entries: entries, total: nil)
    #expect(
      fitted.stacked == [0.25, 0.75] && fitted.filled == 1 && fitted.separate == [0.25, 0.75])

    // A total above the sum leaves a part of the track unfilled.
    let roomy = StackedBarChartShares(entries: entries, total: 32)
    #expect(roomy.stacked == [0.125, 0.375] && roomy.filled == 0.5)
    #expect(roomy.separate == [0.125, 0.375])

    // A total below the sum fits the stacked track to the sum, and each entry to the total.
    let tight = StackedBarChartShares(entries: entries, total: 8)
    #expect(tight.filled == 1 && tight.separate == [0.5, 1])

    #expect(StackedBarChartShares(marks: roomy.marks) == roomy)
    #expect(roomy.marks.count == 2 * (2 * entries.count + 1))
    #expect(StackedBarChartShares(entries: [], total: nil).marks == [1, 0])
  }

  @Test("Sparkline marks hold the presence and the level of each sample")
  func sparklineGeometry() {
    #expect(sparklineMarks([1, .nan, 3, 2]) == [1, 0, 0, 0, 1, 1, 1, 0.5])
    #expect(sparklineMarks([]) == [])
    #expect(sparklineGlyphString(marks: []) == "[]")
    // One distinct finite value draws at the middle level.
    #expect(sparklineGlyphString(marks: sparklineMarks([5, .infinity, 5])) == "▄ ▄")
    #expect(sparklineGlyphString(marks: [1, 0, 1, 1, 0, 0.5]) == "▁█ ")
  }

  @Test("Calendar marks hold the presence and the intensity of each cell")
  func calendarGeometry() {
    let marks = calendarHeatmapMarks(grid: [[nil, 0, 4], [8, -2, 1e-320]])
    #expect(marks.count == 12)
    #expect(Array(marks[0..<6]) == [0, 0, 1, 0, 1, 0.5])
    #expect(Array(marks[6..<10]) == [1, 1, 1, 0.25])
    // Only a day whose value is 0 has the intensity 0.
    #expect(marks[10] == 1 && marks[11] > 0 && marks[11] < 0.25)
    // A value that is not a number draws at the full intensity, as at rest.
    #expect(calendarHeatmapMarks(grid: [[.nan, 2]]) == [1, 1, 1, 1])
  }

  @Test("Line marks hold the presence and the plot position of each point")
  func lineGeometry() {
    let points: [LineChartPoint] = [.init(x: 0, y: 0), .init(x: 1, y: .nan), .init(x: 2, y: 10)]
    let domain = plotDomain(series: [.init("s", points: points)])
    #expect(lineChartMarks(points: points, domain: domain) == [1, 0, 0, 0, 0, 0, 1, 1, 1])
    #expect(lineChartMarks(points: points, domain: nil) == Array(repeating: 0, count: 9))
    // Every point of a flat Y domain is in the top row.
    let level: [LineChartPoint] = [.init(x: 0, y: 3), .init(x: 4, y: 3)]
    #expect(
      lineChartMarks(points: level, domain: plotDomain(series: [.init("s", points: level)]))
        == [1, 0, 1, 1, 1, 1])

    let unit = lineChartUnitPoints(marks: [1, 0.25, 0.5, 0, 0, 0])
    #expect(unit[0] == LineChartPoint(x: 0.25, y: 0.5))
    #expect(unit[1].x.isNaN && unit[1].y.isNaN)
  }

  @Test("Mark geometry is finite and in the unit range for nonfinite and extreme data")
  func geometryOfExtremeData() {
    let extremes: [Double] = [
      .nan, .infinity, -.infinity, .greatestFiniteMagnitude, -.greatestFiniteMagnitude, 0, -0.0,
      .leastNonzeroMagnitude, 1, -3,
    ]
    func expectUnit(_ geometry: [Double], _ comment: Comment) {
      #expect(geometry.allSatisfy { $0.isFinite && (0...1).contains($0) }, comment)
    }
    for first in extremes {
      for second in extremes {
        let entries: [BarChartEntry] = [.init("a", value: first), .init("b", value: second)]
        expectUnit(barChartFractions(entries), "bar \(first) \(second)")
        expectUnit(
          StackedBarChartShares(entries: entries, total: nil).marks, "stacked \(first) \(second)")
        expectUnit(
          StackedBarChartShares(entries: entries, total: first).marks,
          "stacked with total \(first) \(second)")
        expectUnit(
          comparisonChartMarks([.init("a", current: first, baseline: second)]),
          "comparison \(first) \(second)")
        expectUnit(
          comparisonChartMarks([.init("a", current: 1, baseline: second, total: first)]),
          "comparison with total \(first) \(second)")
        expectUnit(sparklineMarks([first, second, 2]), "sparkline \(first) \(second)")
        expectUnit(
          calendarHeatmapMarks(grid: [[first, second, nil]]), "calendar \(first) \(second)")
        let points: [LineChartPoint] = [.init(x: first, y: second), .init(x: 1, y: 2)]
        expectUnit(
          lineChartMarks(points: points, domain: plotDomain(series: [.init("s", points: points)])),
          "line \(first) \(second)")
        #expect((0...1).contains(progressFraction(value: first, total: second)))
        #expect((0...1).contains(thresholdGaugeMarkerFraction(value: first, total: second)))
      }
    }
  }

  // MARK: - Sampled geometry draws what authored data draws

  @Test("Points in plot units occupy the cells of the authored points")
  func unitDomainRasterIsExact() {
    var generator = ChartTestGenerator(seed: 0x51A7)
    for style in [LineChartSeriesStyle.line, .area, .step] {
      for _ in 0..<60 {
        let series: [LineChartSeries] = (0..<generator.int(in: 1...3)).map { index in
          .init(
            "s\(index)",
            points: (0..<generator.int(in: 0...9)).map { _ in
              // A few gaps, repeated coordinates and unordered X values.
              .init(
                x: generator.int(in: 0...11) == 0 ? .nan : Double(generator.int(in: -4...12)),
                y: generator.int(in: 0...11) == 0 ? .infinity : Double(generator.int(in: -30...30)))
            }, style: style)
        }
        let domainOrNil = plotDomain(series: series)
        let domain = domainOrNil ?? LineChartDomain(x: 0...1, y: 0...1)
        let unitSeries = series.map { authored in
          var plotted = authored
          plotted.points = lineChartUnitPoints(
            marks: lineChartMarks(points: authored.points, domain: domainOrNil))
          return plotted
        }
        for (width, height) in [(22, 5), (9, 3), (1, 1), (40, 12)] {
          let baselineRow = yCell(value: 0, domain: domain.y, plotHeight: height)
          #expect(
            composeSeriesGrids(
              series: unitSeries, domain: lineChartUnitDomain, plotWidth: width,
              plotHeight: height, baselineRow: baselineRow)
              == composeSeriesGrids(
                series: series, domain: domain, plotWidth: width, plotHeight: height,
                baselineRow: baselineRow))
        }
      }
    }
  }

  @Test("Sampled shares at the authored geometry give the widths of the authored entries")
  func sampledStackedWidthsAreExact() {
    var generator = ChartTestGenerator(seed: 0xBA55)
    for _ in 0..<400 {
      let entries: [BarChartEntry] = (0..<generator.int(in: 0...6)).map { index in
        .init("e\(index)", value: Double(generator.int(in: -3...24)) / 2)
      }
      let total: Double? = generator.int(in: 0...2) == 0 ? nil : Double(generator.int(in: 0...64))
      let effectiveTotal = stackedBarEffectiveTotal(entries, total: total)
      let shares = StackedBarChartShares(entries: entries, total: total)
      for barWidth in [1, 7, 16, 33] {
        #expect(
          stackedBarWidths(shares: shares.stacked, filledShare: shares.filled, barWidth: barWidth)
            == stackedBarWidths(entries: entries, total: effectiveTotal, barWidth: barWidth))
        for index in entries.indices {
          #expect(
            stackedBarWidths(
              shares: [shares.separate[index]], filledShare: shares.separate[index],
              barWidth: barWidth)
              == stackedBarWidths(
                entries: [entries[index]], total: effectiveTotal, barWidth: barWidth))
        }
      }
    }
  }

  @Test("Sampled stacked widths stay inside the track for any shares")
  func sampledStackedWidthsStayInTheTrack() {
    var generator = ChartTestGenerator(seed: 0x57AC)
    for _ in 0..<600 {
      // Shares as a spring samples them: below 0, above 1, and summing past 1.
      var shares = (0..<generator.int(in: 0...7)).map { _ in
        Double(generator.int(in: -20...140)) / 100
      }
      if generator.int(in: 0...9) == 0, !shares.isEmpty { shares[0] = .nan }
      let filledShare = Double(generator.int(in: -20...140)) / 100
      for barWidth in [1, 5, 16] {
        let widths = stackedBarWidths(shares: shares, filledShare: filledShare, barWidth: barWidth)
        #expect(widths.count == shares.count)
        #expect(widths.allSatisfy { $0 >= 0 })
        #expect(widths.reduce(0, +) <= barWidth)
      }
    }
  }

  @Test("A sampled line chart keeps its series and ignores a sample of another shape")
  func sampledSeries() throws {
    let series: [LineChartSeries] = [
      .init("a", points: [.init(x: 0, y: 0), .init(x: 1, y: 10)], style: .area, tone: .info),
      .init("b", points: [.init(x: 0, y: 10), .init(x: 1, y: .nan), .init(x: 2, y: 0)]),
    ]
    let domain = plotDomain(series: series)
    let authored = series.map { lineChartMarks(points: $0.points, domain: domain) }
    func sample(_ marks: [[Double]]) -> AnimatableArray<AnimatableArray<Double>> {
      .init(marks.map { .init($0) })
    }

    #expect(lineChartSampledSeries(series, authored: authored, sample: nil) == nil)
    #expect(lineChartSampledSeries(series, authored: authored, sample: sample(authored)) == nil)
    // Another number of series.
    #expect(
      lineChartSampledSeries(series, authored: authored, sample: sample([authored[0]])) == nil)

    // The first series has a sample. The second has a sample with another number of points,
    // so it draws its authored points.
    let moved: [Double] = [1, 0, 0.5, 1, 0.5, 1.5]
    let sampled = try #require(
      lineChartSampledSeries(
        series, authored: authored, sample: sample([moved, Array(authored[1].prefix(6))])))
    #expect(sampled.map(\.label) == ["a", "b"])
    #expect(sampled.map(\.style) == [.area, .line])
    #expect(sampled[0].tone == .info)
    #expect(sampled[0].points == [.init(x: 0, y: 0.5), .init(x: 0.5, y: 1)])
    #expect(sampled[1].points.count == 3)
    #expect(sampled[1].points[0] == LineChartPoint(x: 0, y: 1))
    #expect(sampled[1].points[1].x.isNaN)
    #expect(sampled[1].points[2] == LineChartPoint(x: 1, y: 0))
  }
}

/// The text of a one-shot render of `view`.
@MainActor
private func chartLines<V: View>(_ view: V) -> [String] {
  ContractTestRenderer().render(
    view, context: .init(identity: testIdentity("ChartMarkGeometry")),
    proposal: .init(width: 24, height: 1)
  ).rasterSurface.lines
}

/// A small deterministic generator, so a failing case is the same case on every run.
private struct ChartTestGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    state = seed
  }

  mutating func int(in range: ClosedRange<Int>) -> Int {
    // SplitMix64.
    state &+= 0x9E37_79B9_7F4A_7C15
    var mixed = state
    mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
    mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
    mixed ^= mixed >> 31
    return range.lowerBound + Int(mixed % UInt64(range.count))
  }
}
