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

  @Test("The animated marks return the authored geometry and keep a sample apart from it")
  func animatedMarksKeepAuthoredGeometry() {
    var marks = ChartAnimatedMarks(geometry: 0.25) { sample in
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

  @Test(
    "The review covers the marks and contains its data stepper when the label wraps",
    arguments: [(width: 12, track: "█████████▋──"), (width: 24, track: "███████████████████▎────")]
  )
  func reviewStandsForTheMarks(width: Int, track: String) throws {
    let snapshot = ContractTestRenderer().render(
      Meter("Load", value: 80, total: 100, barWidth: width),
      context: .init(identity: testIdentity("ChartMarkGeometry")),
      proposal: .init(width: 40, height: 4))
    #expect(snapshot.rasterSurface.lines[1] == track)

    let nodes = snapshot.semanticSnapshot.accessibilityNodes
    let review = try #require(nodes.first { $0.label == "Meter data" })
    #expect(review.rect.origin == CellPoint(x: 0, y: 1) && review.rect.size.width == width)
    // The review receives the track's width. The stepper takes its natural
    // width within that space, moving its buttons below the label if needed.
    let position = try #require(nodes.first { $0.label == "Data position" })
    #expect(!position.rect.isEmpty)
    #expect(review.rect.intersection(position.rect) == position.rect)
    #expect(position.control?.value == .number(1))
    #expect(position.properties?.valueDescription == "Value, Value 80.0")
    // The glyphs of the track are not in the accessibility tree.
    #expect(!nodes.contains { $0.label?.contains("█") == true })
    #expect(snapshot.semanticSnapshot.focusRegions.isEmpty)
  }

  // MARK: - The vector that the framework interpolates

  @Test("A mark vector adds and subtracts position by position, with zeros past its end")
  func vectorArithmetic() {
    let short = ChartMarkVector([1, 2])
    let long = ChartMarkVector([10, 20, 30, 40])
    #expect((short + long).prefix(4) == [11, 22, 30, 40])
    #expect((long + short).prefix(4) == [11, 22, 30, 40])
    #expect((long - short).prefix(4) == [9, 18, 30, 40])
    #expect((short - long).prefix(4) == [-9, -18, -30, -40])
    #expect(short + .zero == short && .zero + short == short)
    #expect((short - short) == .zero)
    #expect(short.prefix(4) == [1, 2, 0, 0] && short.prefix(1) == [1] && short.count == 2)
    #expect(short[1] == 2 && short[5] == 0 && short[-1] == 0)

    var scaled = long
    scaled.scale(by: 0.5)
    #expect(scaled.prefix(4) == [5, 10, 15, 20])
    #expect(short.magnitudeSquared == 5 && ChartMarkVector.zero.magnitudeSquared == 0)
  }

  @Test("Mark vectors that differ only in zeros at their ends are equal")
  func vectorEquality() {
    #expect(ChartMarkVector([1, 2]) == ChartMarkVector([1, 2, 0, 0]))
    #expect(ChartMarkVector([0, 0]) == .zero)
    #expect(ChartMarkVector([1, 2]) != ChartMarkVector([1, 2, 3]))
    #expect(ChartMarkVector([1, 2]) != ChartMarkVector([2, 1]))
  }

  @Test("The framework's interpolation is defined between vectors of any two lengths")
  func vectorInterpolation() {
    // What the animation controller computes for a sample: from + (to - from) * progress.
    func sample(_ from: ChartMarkVector, _ to: ChartMarkVector, _ progress: Double)
      -> ChartMarkVector
    {
      var delta = to - from
      delta.scale(by: progress)
      return from + delta
    }
    let two = ChartMarkVector([1, 0.25, 1, 0.75])
    let three = ChartMarkVector([1, 0.75, 1, 0.25, 1, 1])
    // More marks: the marks that stay interpolate, and the new mark comes from zeros.
    #expect(sample(two, three, 0.5).prefix(6) == [1, 0.5, 1, 0.5, 0.5, 0.5])
    #expect(sample(two, three, 0) == two)
    #expect(sample(two, three, 1) == three)
    // Fewer marks: the sample is longer than the new geometry, and its end goes to zeros.
    let fewer = sample(three, two, 0.5)
    #expect(fewer.count == 6)
    #expect(fewer.prefix(6) == [1, 0.5, 1, 0.5, 0.5, 0.5])
    #expect(sample(three, two, 1) == two)
    // The presence of a mark that both have stays exactly 1 for any progress.
    for progress in [0.1, 0.3, 0.7, 1.08, -0.04] {
      #expect(sample(two, three, progress)[0] == 1)
      #expect(sample(three, two, progress)[2] == 1)
    }
  }

  @Test("A keyed vector matches the parts of two data sets by key")
  func keyedVectorArithmetic() {
    let old = ChartKeyedMarkVector(["cpu": ChartMarkVector([1, 2]), "mem": ChartMarkVector([4])])
    let new = ChartKeyedMarkVector(["mem": ChartMarkVector([6, 8]), "disk": ChartMarkVector([3])])
    let sum = old + new
    #expect(sum["cpu"].prefix(2) == [1, 2] && sum["mem"].prefix(2) == [10, 8])
    #expect(sum["disk"].prefix(1) == [3] && sum["net"] == .zero)
    let difference = new - old
    #expect(difference["cpu"].prefix(2) == [-1, -2] && difference["mem"].prefix(2) == [2, 8])
    #expect(difference["disk"].prefix(1) == [3])

    var scaled = old
    scaled.scale(by: 2)
    #expect(scaled["cpu"].prefix(2) == [2, 4] && scaled.magnitudeSquared == 4 * 21)
    #expect((old - old) == .zero && old + .zero == old)
    #expect(old == ChartKeyedMarkVector(["cpu": .init([1, 2, 0]), "mem": .init([4]), "x": .zero]))
    #expect(old != new)
  }

  // MARK: - What a chart draws for a sample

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
    // Geometry that is not in the layout of its marks draws as authored.
    #expect(chartDrawnMarks(.init([1, 0.5, 1]), authored: [1, 0.2, 1], coordinates: 1) == nil)
  }

  @Test("The marks of a longer sample that the new data still has draw from its first numbers")
  func drawnMarksOfALongerSample() {
    // The old data had three marks and the new data has two. The third mark is on its way to
    // zeros, and a chart that draws each entry on its own does not draw it.
    let authored: [Double] = [1, 0.2, 1, 0.8]
    #expect(
      chartDrawnMarks(.init([1, 0.5, 1, 0.6, 0.5, 0.45]), authored: authored, coordinates: 1)
        == [1, 0.5, 1, 0.6])
    // A sample that is shorter than the authored geometry is 0 past its end.
    #expect(
      chartDrawnMarks(.init([1, 0.5]), authored: authored, coordinates: 1) == [1, 0.5, 1, 0.8])
    #expect(chartDrawnMarks(.zero, authored: authored, coordinates: 1) == nil)
  }

  @Test("A mark that the new data omits is not drawn, and a mark that enters draws at once")
  func drawnMarksThatEnterAtOnce() {
    // The second mark is missing in the authored data: it stays missing.
    #expect(
      chartDrawnMarks(.init([1, 0.5, 0.4, 0.3]), authored: [1, 0.2, 0, 0], coordinates: 1)
        == [1, 0.5, 0, 0])
    // The second mark is new or was a gap: its presence is between 0 and 1, and it draws at
    // its authored fraction at once.
    #expect(
      chartDrawnMarks(.init([1, 0.5, 0.4, 0.3]), authored: [1, 0.2, 1, 0.8], coordinates: 1)
        == [1, 0.5, 1, 0.8])
    // A spring carries the presence of such a mark past 1. It still draws as authored.
    #expect(
      chartDrawnMarks(.init([1, 0.5, 1.1, 0.9]), authored: [1, 0.2, 1, 0.8], coordinates: 1)
        == [1, 0.5, 1, 0.8])
    // Marks that replace no marks all enter, so nothing moves.
    #expect(
      chartDrawnMarks(.init([0.5, 0.1, 0.5, 0.4]), authored: [1, 0.2, 1, 0.8], coordinates: 1)
        == nil)
  }

  @Test("A mark of a whole enters from zero")
  func drawnMarksThatEnterFromZero() {
    // The second mark is half way in: it draws at its sampled share.
    #expect(
      chartDrawnMarks(
        .init([1, 0.7, 0.5, 0.2]), authored: [1, 0.6, 1, 0.4], coordinates: 1, entering: .fromZero)
        == [1, 0.7, 1, 0.2])
  }

  @Test("A mark of a series enters from the nearest mark that stays, and travels with it")
  func drawnMarksThatEnterFromAStayingMark() {
    // A series of two points gets a third point. The second point is on its way from 0.75 to
    // 0.5, and the third is to end at 1.
    let authored: [Double] = [1, 0, 1, 0.5, 1, 1]
    func drawn(_ progress: Double) -> [Double]? {
      let second = 0.75 + (0.5 - 0.75) * progress
      return chartDrawnMarks(
        .init([1, 0, 1, second, progress, progress]), authored: authored, coordinates: 1,
        entering: .fromStayingMark)
    }
    // On the first frame the new point is on the point that stays.
    #expect(drawn(0) == [1, 0, 1, 0.75, 1, 0.75])
    // Half way, the point that stays is at 0.625, and the new point is half of its final
    // distance beyond it.
    #expect(drawn(0.5) == [1, 0, 1, 0.625, 1, 0.875])
    #expect(drawn(1) == nil)
    // The points keep their order on every frame.
    for progress in stride(from: 0.0, through: 1.2, by: 0.1) {
      let marks = drawn(progress) ?? authored
      #expect(marks[1] <= marks[3] && marks[3] <= marks[5])
    }

    // A mark before the first mark that stays enters from that mark.
    #expect(
      chartDrawnMarks(
        .init([0.5, 0.1, 1, 0.5]), authored: [1, 0.25, 1, 1], coordinates: 1,
        entering: .fromStayingMark) == [1, 0.125, 1, 0.5])
    // With no mark that stays, the marks draw as authored.
    #expect(
      chartDrawnMarks(
        .init([0.5, 0.1, 0.5, 0.4]), authored: [1, 0.2, 1, 0.8], coordinates: 1,
        entering: .fromStayingMark) == nil)
  }

  @Test("The marks of a series that the new data no longer has fold into the last mark that stays")
  func exitingMarks() {
    // A series of three points loses its third point, which was at 1. The second point is on
    // its way from 0.5 to 1.
    let authored: [Double] = [1, 0, 1, 1]
    func exiting(_ progress: Double) -> [Double] {
      let second = 0.5 + (1 - 0.5) * progress
      return chartExitingMarks(
        .init([1, 0, 1, second, 1 - progress, 1 * (1 - progress)]), authored: authored,
        coordinates: 1)
    }
    // On the first frame the point is where the old data drew it.
    #expect(exiting(0) == [1, 1])
    // The second point passes 0.75 half way, and the third point is still beyond it.
    #expect(exiting(0.5) == [1, 1])
    #expect(exiting(1) == [])

    // A point at 0.75 folds into a point that stays at 0.25.
    func folding(_ progress: Double) -> [Double] {
      chartExitingMarks(
        .init([1, 0.25, 1 - progress, 0.75 * (1 - progress)]), authored: [1, 0.25],
        coordinates: 1)
    }
    #expect(folding(0) == [1, 0.75])
    #expect(folding(0.5) == [1, 0.5])
    #expect(folding(0.75) == [1, 0.375])
    // A spring passes the end: the point is gone.
    #expect(folding(1.05) == [])

    // There is nothing to fold into without a mark that stays, and no mark is left in a
    // sample of the authored length.
    let unanchored = ChartMarkVector([0.5, 0.2, 0.5, 0.4])
    #expect(chartExitingMarks(unanchored, authored: [1, 0.4], coordinates: 1) == [])
    #expect(chartExitingMarks(.init([1, 0.3]), authored: [1, 0.4], coordinates: 1) == [])
    #expect(chartExitingMarks(nil, authored: [1, 0.4], coordinates: 1) == [])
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

    // The filled share comes first, and an entry keeps its place when entries are added.
    #expect(roomy.marks == [1, 0.5, 0, 1, 0.125, 0.125, 1, 0.375, 0.375])
    #expect(StackedBarChartShares(marks: roomy.marks) == roomy)
    #expect(StackedBarChartShares(entries: [], total: nil).marks == [1, 0, 0])
    #expect(StackedBarChartShares(marks: [1, 0, 0]).stacked == [])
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

  @Test("Calendar marks hold the presence and the intensity of each cell, week by week")
  func calendarGeometry() {
    // Two rows of three week columns.
    let marks = calendarHeatmapMarks(grid: [[nil, 0, 4], [8, -2, 1e-320]])
    #expect(marks.count == 3)
    #expect(marks[0] == [0, 0, 1, 1])
    #expect(marks[1] == [1, 0, 1, 0.25])
    // Only a day whose value is 0 has the intensity 0.
    #expect(marks[2][0...1] == [1, 0.5])
    #expect(marks[2][2] == 1 && marks[2][3] > 0 && marks[2][3] < 0.25)
    // A value that is not a number draws at the full intensity, as at rest.
    #expect(calendarHeatmapMarks(grid: [[.nan, 2]]) == [[1, 1], [1, 1]])
    #expect(calendarHeatmapMarks(grid: []) == [])
  }

  @Test("A week of a calendar heatmap keeps its day number when the range changes")
  func calendarColumnDays() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    func day(_ index: Int) -> Date {
      Date(timeIntervalSinceReferenceDate: Double(index * 86_400 + 43_200))
    }
    func firstDay(_ range: ClosedRange<Date>, _ weekStart: CalendarHeatmapWeekStart) -> Int {
      calendarHeatmapFirstColumnDay(range: range, calendar: calendar, weekStart: weekStart)
    }
    // The reference date is a Monday, so day 0 starts a week that starts on Monday.
    #expect(firstDay(day(0)...day(20), .monday) == 0)
    #expect(firstDay(day(3)...day(20), .monday) == 0)
    #expect(firstDay(day(7)...day(30), .monday) == 7)
    #expect(firstDay(day(9)...day(9), .monday) == 7)
    // A week that starts on Sunday starts a day earlier.
    #expect(firstDay(day(0)...day(20), .sunday) == -1)
    #expect(firstDay(day(7)...day(30), .sunday) == 6)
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
          calendarHeatmapMarks(grid: [[first, second, nil]]).flatMap { $0 },
          "calendar \(first) \(second)")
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

  @Test("A sampled line chart matches its series by label and their points by position")
  func sampledSeries() throws {
    let series: [LineChartSeries] = [
      .init("a", points: [.init(x: 0, y: 0), .init(x: 2, y: 10)], style: .area, tone: .info),
      .init("b", points: [.init(x: 0, y: 10), .init(x: 1, y: .nan), .init(x: 2, y: 0)]),
    ]
    let domain = plotDomain(series: series)
    let authored = series.map { lineChartMarks(points: $0.points, domain: domain) }
    #expect(authored == [[1, 0, 0, 1, 1, 1], [1, 0, 1, 0, 0, 0, 1, 1, 0]])
    let keys = lineChartSeriesKeys(series)
    #expect(keys == [.init(label: "a", occurrence: 0), .init(label: "b", occurrence: 0)])
    func sampled(_ marks: [LineChartSeriesKey: [Double]]) -> [LineChartSeries]? {
      lineChartSampledSeries(
        series, authored: authored, keys: keys,
        sample: ChartKeyedMarkVector(marks.mapValues { ChartMarkVector($0) }))
    }

    #expect(lineChartSampledSeries(series, authored: authored, keys: keys, sample: nil) == nil)
    #expect(sampled([keys[0]: authored[0], keys[1]: authored[1]]) == nil)

    // The first series has a sample. The second has a label that the old data did not have,
    // and the old data had a series that is gone.
    let moved = try #require(
      sampled([
        keys[0]: [1, 0, 0.5, 1, 0.5, 1.5], .init(label: "gone", occurrence: 0): [1, 0.5, 0.5],
      ]))
    #expect(moved.map(\.label) == ["a", "b"])
    #expect(moved.map(\.style) == [.area, .line])
    #expect(moved[0].tone == .info)
    #expect(moved[0].points == [.init(x: 0, y: 0.5), .init(x: 0.5, y: 1)])
    #expect(moved[1].points.count == 3)
    #expect(moved[1].points[0] == LineChartPoint(x: 0, y: 1))
    #expect(moved[1].points[1].x.isNaN)
    #expect(moved[1].points[2] == LineChartPoint(x: 1, y: 0))

    // The first series had one point, at the middle of the plot. Half way, that point is a
    // quarter of the way in, and the new point is half of its final distance beyond it.
    let extended = try #require(sampled([keys[0]: [1, 0.25, 0.25, 0.5, 0.5, 0.5]]))
    #expect(extended[0].points == [.init(x: 0.25, y: 0.25), .init(x: 0.75, y: 0.75)])

    // The first series had a third point, at the right edge and half way up. Half way, it is
    // on its way to the point that stays before it.
    let shortened = try #require(
      sampled([keys[0]: [1, 0, 0, 1, 0.75, 1, 0.5, 0.5, 0.25], keys[1]: authored[1]]))
    #expect(
      shortened[0].points
        == [.init(x: 0, y: 0), .init(x: 0.75, y: 1), .init(x: 1, y: 0.75)])
    #expect(shortened[1].points.count == 3)
  }

  @Test("Series with one label have keys in their order")
  func seriesKeys() {
    let keys = lineChartSeriesKeys([
      .init("cpu", points: []), .init("", points: []), .init("cpu", points: []),
      .init("", points: []),
    ])
    #expect(
      keys == [
        .init(label: "cpu", occurrence: 0), .init(label: "", occurrence: 0),
        .init(label: "cpu", occurrence: 1), .init(label: "", occurrence: 1),
      ])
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
