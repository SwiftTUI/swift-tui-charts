import SwiftTUICharts
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

// How chart animations behave past the plain case: a new target in flight, a spring with
// bounce, a change in the number of marks, missing and nonfinite data, and the charts that
// have no marks to animate.
@MainActor
@Suite("Chart animation behavior")
struct ChartAnimationBehaviorTests {
  // MARK: - A new target in flight

  /// Ten frames long, so a retarget after four frames is at 40% of the way.
  private var tenFrames: Animation { .linear(duration: .milliseconds(330)) }

  @Test("A scalar chart retargets in flight from the value on screen")
  func scalarRetarget() throws {
    // The meter goes from 20% toward 80%, and at 40% of the way it gets the new target 5%.
    let runner = ChartStageRunner(animation: tenFrames) { stage in
      AnimatedChartView(chart: .meter, stage: stage)
    }
    let host = try runner.harness()
    defer { host.shutdown() }

    try host.press(ChartStageChange.animated.key)
    try host.advance(by: .milliseconds(132))
    let trackInFlight = host.frame.cells[2]
    #expect(filledCells(host.lines[2]) == 5)

    try host.press(ChartStageChange.animated.key)
    #expect(host.frame.cells[2] == trackInFlight)
    #expect(host.lines[1].hasSuffix(" 5%"))

    let frames = try framesUntilRest(host)
    let filled = frames.map { filledCells($0.lines[2]) }
    // Down from the 5 cells on screen. The animation never visits the 10 cells of 80%.
    #expect(filled == filled.sorted(by: >))
    #expect(filled.first.map { $0 <= 5 } == true)
    #expect(frames.last == (try runner.restingFrame(stage: 2)))
  }

  @Test("An array-valued chart retargets in flight from the values on screen")
  func arrayRetarget() throws {
    // The bars go from 3 and 12 cells toward 12 and 3 cells. At 40% of the way they get new
    // targets of 9 and 12 cells.
    let runner = ChartStageRunner(animation: tenFrames) { stage in
      AnimatedChartView(chart: .barChart, stage: stage)
    }
    let host = try runner.harness()
    defer { host.shutdown() }
    // A row is a label of 8 columns, a space, then the track of 12 cells.
    let track = 9..<21

    try host.press(ChartStageChange.animated.key)
    try host.advance(by: .milliseconds(132))
    let tracksInFlight = [host.frame.cells[2][track], host.frame.cells[3][track]]
    #expect(filledCells(host.lines[2]) == 7)
    #expect(filledCells(host.lines[3]) == 8)

    try host.press(ChartStageChange.animated.key)
    #expect([host.frame.cells[2][track], host.frame.cells[3][track]] == tracksInFlight)
    #expect(host.lines[2].hasSuffix(" 9") && host.lines[3].hasSuffix(" 12"))

    let frames = try framesUntilRest(host)
    let api = frames.map { filledCells($0.lines[2]) }
    let jobs = frames.map { filledCells($0.lines[3]) }
    #expect(api == api.sorted() && api.first.map { $0 >= 7 } == true)
    // The second bar never drops toward the 3 cells of the target it left.
    #expect(jobs == jobs.sorted() && jobs.first.map { $0 >= 8 } == true)
    #expect(frames.last == (try runner.restingFrame(stage: 2)))
  }

  // MARK: - A spring with bounce

  private var bouncy: Animation { .spring(duration: .milliseconds(400), bounce: 0.5) }

  @Test("A spring carries a scalar chart past its target and back")
  func scalarSpring() throws {
    let runner = ChartStageRunner(animation: bouncy) { stage in
      AnimatedChartView(chart: .meter, stage: stage)
    }
    let frames = try runner.frames(after: .animated)
    let filled = frames.map { filledCells($0.lines[2]) }
    // 80% of 12 cells is 10 cells. The spring passes it and settles on it.
    #expect(filled.max() == 11)
    #expect(filled.last == 10)
    #expect(frames.last == (try runner.restingFrame(stage: 1)))
  }

  @Test("A spring keeps the bars of an array-valued chart inside their tracks")
  func arraySpring() throws {
    // The first bar goes to the full track and the second to the empty one, so the spring
    // samples fractions above 1 and below 0.
    let runner = ChartStageRunner(animation: bouncy) { stage in
      BarChart(
        "Queues",
        entries: [
          .init("api", value: stage == 0 ? 2 : 16), .init("jobs", value: stage == 0 ? 16 : 0),
          .init("sync", value: stage == 0 ? 0 : 8),
        ])
    }
    let frames = try runner.frames(after: .animated)
    #expect(frames.count > 10)
    for frame in frames {
      for row in 2...4 {
        let track = String(frame.lines[row].dropFirst(9).prefix(12))
        #expect(track.count == 12 && track.allSatisfy { "▏▎▍▌▋▊▉█─".contains($0) })
      }
    }
    // The third bar ends at 6 cells, and the spring shows it past that on the way.
    #expect(frames.map { filledCells($0.lines[4]) }.max() == 7)
    #expect(frames.last == (try runner.restingFrame(stage: 1)))
  }

  @Test("A spring keeps a stacked track at its width and a line inside its plot")
  func compoundSpring() throws {
    let stacked = ChartStageRunner(animation: bouncy) { stage in
      StackedBarChart(
        "Mix",
        entries: [
          .init("a", value: stage == 0 ? 1 : 15, tone: .info),
          .init("b", value: stage == 0 ? 15 : 1, tone: .success),
        ])
    }
    let stackedFrames = try stacked.frames(after: .animated)
    #expect(stackedFrames.count > 10)
    #expect(
      stackedFrames.allSatisfy {
        $0.lines[2].count == 16 && $0.lines[2].allSatisfy { "▏▎▍▌▋▊▉█".contains($0) }
      })
    #expect(stackedFrames.last == (try stacked.restingFrame(stage: 1)))

    let line = ChartStageRunner(animation: bouncy) { stage in
      AnimatedChartView(chart: .areaChart, stage: stage)
    }
    let new = try line.restingFrame(stage: 1)
    let lineFrames = try line.frames(after: .animated)
    #expect(lineFrames.count > 10)
    for frame in lineFrames {
      // Nothing is drawn in the axis columns, below the plot or to the right of it.
      for row in 2...6 {
        #expect(frame.cells[row][0..<7] == new.cells[row][0..<7])
        #expect(frame.cells[row][30...] == new.cells[row][30...])
      }
      #expect(Array(frame.cells[7...]) == Array(new.cells[7...]))
    }
    #expect(lineFrames.last == new)
  }

  // MARK: - A change in the number of marks

  private func bars(_ values: (String, Double)...) -> [BarChartEntry] {
    values.map { BarChartEntry($0.0, value: $0.1) }
  }

  @Test("The bars that stay animate when an entry is added, and the new bar draws at once")
  func barAdded() throws {
    // Two bars of 3 and 12 cells become three bars of 12, 3 and 7 cells.
    let old = bars(("api", 2), ("jobs", 8))
    let new = bars(("api", 16), ("jobs", 4), ("new", 9))
    let runner = ChartStageRunner { stage in
      BarChart("Queues", entries: stage == 0 ? old : new)
    }
    let rest = try runner.restingFrame(stage: 1)
    let frames = try runner.frames(after: .animated)
    let api = frames.map { filledCells($0.lines[2]) }
    let jobs = frames.map { filledCells($0.lines[3]) }
    #expect(api.first == 3 && api.last == 12 && api == api.sorted() && distinctCount(api) > 2)
    #expect(jobs.first == 12 && jobs.last == 3 && jobs == jobs.sorted(by: >))
    #expect(distinctCount(jobs) > 2)
    // The framework fades the new row in, so the first frame does not show it yet. From the
    // second frame on its bar has its final length.
    #expect(frames.dropFirst().allSatisfy { $0.lines[4] == rest.lines[4] })
    #expect(frames.last == rest)
  }

  @Test("The bars that stay animate when an entry is removed")
  func barRemoved() throws {
    let old = bars(("api", 16), ("jobs", 4), ("new", 9))
    let new = bars(("api", 2), ("jobs", 8))
    let runner = ChartStageRunner { stage in
      BarChart("Queues", entries: stage == 0 ? old : new)
    }
    let rest = try runner.restingFrame(stage: 1)
    let frames = try runner.frames(after: .animated)
    let api = frames.map { filledCells($0.lines[2]) }
    let jobs = frames.map { filledCells($0.lines[3]) }
    #expect(api.first == 12 && api.last == 3 && api == api.sorted(by: >))
    #expect(jobs.first == 3 && jobs.last == 12 && jobs == jobs.sorted())
    #expect(distinctCount(api) > 2 && distinctCount(jobs) > 2)
    // The labels and the values of the rows that stay are the new ones on every frame.
    #expect(frames.allSatisfy { $0.lines[2].hasSuffix(" 2") && $0.lines[3].hasSuffix(" 8") })
    #expect(frames.last == rest)
  }

  @Test("Bars that replace no bars draw at their values")
  func barsFromNoEntries() throws {
    let new = bars(("api", 16), ("jobs", 8))
    let runner = ChartStageRunner { stage in
      BarChart("Queues", entries: stage == 0 ? [] : new)
    }
    let rest = try runner.restingFrame(stage: 1)
    let frames = try runner.frames(after: .animated)
    // The framework fades the new rows in, so the first frame does not show them yet. From
    // the second frame on the bars have their final lengths.
    #expect(frames.count > 2)
    #expect(frames.dropFirst().allSatisfy { $0.lines[2...3] == rest.lines[2...3] })
    #expect(frames.last == rest)
  }

  @Test("A retarget in flight between three numbers of bars continues from the bar on screen")
  func retargetAcrossThreeCounts() throws {
    // Two bars, then three, then one. The first bar is in all three data sets: 3 cells, then
    // 12, then 6 of 12.
    let stages = [
      bars(("api", 2), ("jobs", 8)), bars(("api", 16), ("jobs", 4), ("new", 9)),
      bars(("api", 4), ("jobs", 8), ("new", 8), ("last", 1)),
    ]
    let runner = ChartStageRunner(animation: tenFrames) { stage in
      BarChart("Queues", entries: stages[min(stage, 2)])
    }
    let host = try runner.harness()
    defer { host.shutdown() }
    // A row is a label of 8 columns, a space, then the track of 12 cells.
    let track = 9..<21

    try host.press(ChartStageChange.animated.key)
    try host.advance(by: .milliseconds(132))
    // 40% of the way from 3 to 12 cells and from 12 to 3 cells.
    #expect(filledCells(host.lines[2]) == 7 && filledCells(host.lines[3]) == 8)
    let tracksInFlight = [host.frame.cells[2][track], host.frame.cells[3][track]]

    try host.press(ChartStageChange.animated.key)
    #expect([host.frame.cells[2][track], host.frame.cells[3][track]] == tracksInFlight)
    #expect(host.lines[2].hasSuffix(" 4") && host.lines[3].hasSuffix(" 8"))

    let frames = try framesUntilRest(host)
    let api = frames.map { filledCells($0.lines[2]) }
    let jobs = frames.map { filledCells($0.lines[3]) }
    // Down from the 7 cells on screen to 6, and up from the 8 cells on screen to 12.
    #expect(api == api.sorted(by: >) && api.first.map { $0 <= 7 } == true && api.last == 6)
    #expect(jobs == jobs.sorted() && jobs.first.map { $0 >= 8 } == true && jobs.last == 12)
    #expect(frames.last == (try runner.restingFrame(stage: 2)))

    // And back to one bar while the four bars are in flight.
    let shrinking = ChartStageRunner(animation: tenFrames) { stage in
      BarChart("Queues", entries: [stages[2], stages[1], self.bars(("api", 2))][min(stage, 2)])
    }
    let second = try shrinking.harness()
    defer { second.shutdown() }
    try second.press(ChartStageChange.animated.key)
    try second.advance(by: .milliseconds(132))
    let trackInFlight = second.frame.cells[2][track]
    try second.press(ChartStageChange.animated.key)
    #expect(second.frame.cells[2][track] == trackInFlight)
    let last = try framesUntilRest(second)
    #expect(last.last == (try shrinking.restingFrame(stage: 2)))
  }

  @Test("A sparkline extends from its last sample when it gains samples")
  func sparklineGainsSamples() throws {
    let runner = ChartStageRunner { stage in
      Sparkline("Traffic", values: stage == 0 ? [1, 2, 3, 4, 6, 8] : [8, 6, 4, 3, 2, 1, 5, 8])
    }
    let rest = try runner.restingFrame(stage: 1)
    let change = try runner.change(.animated)
    let rows = change.frames.map { Array($0.lines[2]) }
    // On the first frame the six samples that stay are where they were, and the two new
    // samples are on the last of them.
    #expect(String(rows[0]) == change.before.lines[2] + "██")
    #expect(rows.allSatisfy { $0.count == 8 })
    #expect(distinctCount(rows.map { $0[0] }) > 2 && distinctCount(rows.map { $0[6] }) > 2)
    #expect(change.frames.last == rest)
  }

  @Test("A sparkline that loses samples draws the samples that stay from where they were")
  func sparklineLosesSamples() throws {
    let runner = ChartStageRunner { stage in
      Sparkline("Traffic", values: stage == 0 ? [1, 2, 3, 4, 6, 8, 5, 8] : [8, 6, 4, 3, 2, 1])
    }
    let change = try runner.change(.animated)
    let rows = change.frames.map { $0.lines[2] }
    #expect(rows[0] == String(change.before.lines[2].prefix(6)))
    #expect(distinctCount(rows) > 2)
    #expect(change.frames.last == (try runner.restingFrame(stage: 1)))
  }

  @Test("Samples that replace no samples draw at once")
  func sparklineFromNoSamples() throws {
    let runner = ChartStageRunner { stage in
      Sparkline("Traffic", values: stage == 0 ? [] : [8, 6, 4])
    }
    let rest = try runner.restingFrame(stage: 1)
    #expect(try runner.frames(after: .animated).allSatisfy { $0 == rest })
  }

  @Test("The segments of a stacked track make room for a new segment that grows from nothing")
  func stackedSegmentAdded() throws {
    let runner = ChartStageRunner { stage in
      StackedBarChart(
        entries: stage == 0
          ? [.init("a", value: 12, tone: .info), .init("b", value: 4, tone: .success)]
          : [
            .init("a", value: 4, tone: .info), .init("b", value: 4, tone: .success),
            .init("c", value: 8, tone: .warning),
          ], label: { Text("Mix") }, summary: { Text("now") })
    }
    let rest = try runner.restingFrame(stage: 1)
    let change = try runner.change(.animated)
    // The new segment has the third color of the track at rest.
    let newColor = try #require(rest.cells[2][15].style?.foregroundColor)
    #expect(rest.cells[2][0].style?.foregroundColor != newColor)
    let widths = change.frames.map { frame in
      frame.cells[2].count { $0.character == "█" && $0.style?.foregroundColor == newColor }
    }
    // On the first frame the track is the old track, and the new segment has no cell.
    #expect(change.frames[0] == change.before)
    #expect(widths.first == 0 && widths.last == 8 && widths == widths.sorted())
    #expect(distinctCount(widths) > 3)
    // The track is full on every frame.
    #expect(
      change.frames.allSatisfy {
        $0.lines[2].count == 16 && $0.lines[2].allSatisfy { "▏▎▍▌▋▊▉█".contains($0) }
      })
    #expect(change.frames.last == rest)
  }

  private func series(
    _ name: String, _ levels: [Double], tone: BannerTone = .automatic
  ) -> LineChartSeries {
    .init(
      name, points: levels.enumerated().map { .init(x: Double($0.offset), y: $0.element) },
      tone: tone)
  }

  /// The cells of the plot of a line chart of height 5 below the focused row and its header.
  private func plot(_ frame: RasterSurface) -> [[RasterCell]] {
    (2...6).map { Array(frame.cells[$0][7...]) }
  }

  @Test(
    "A line extends from its end when it gains points, and folds into its end when it loses them")
  func linePointCountChange() throws {
    // Both lines span the same levels, so the Y axis stays. The X axis grows or shrinks.
    let short: [Double] = [0, 8, 2, 6]
    let long: [Double] = [8, 0, 6, 2, 8, 0, 4]
    for (old, new) in [(short, long), (long, short)] {
      let runner = ChartStageRunner { stage in
        LineChart(
          "Trend", series: [self.series("cpu", stage == 0 ? old : new)], height: 5, width: 30)
      }
      let rest = try runner.restingFrame(stage: 1)
      let change = try runner.change(.animated)
      // On the first frame the line is where the old data drew it: the new points are on the
      // last point that stays, and the points that leave have not moved yet.
      #expect(plot(change.frames[0]) == plot(change.before))
      #expect(plot(change.frames[0]) != plot(rest))
      #expect(distinctCount(change.frames.map(plot)) > 3)
      // The axes are the new ones from the first frame.
      #expect(change.frames.allSatisfy { Array($0.cells[7...9]) == Array(rest.cells[7...9]) })
      #expect(change.frames.last == rest)
    }
  }

  @Test("A series keeps its line when another series is added before it or removed")
  func lineSeriesAddedOrRemoved() throws {
    // The second series has levels inside the range of the first, so the axes stay.
    let cpu = series("cpu", [0, 8, 2, 6], tone: .info)
    let memory = series("mem", [4, 2, 6, 3], tone: .success)
    for (old, new) in [([cpu], [memory, cpu]), ([memory, cpu], [cpu])] {
      let runner = ChartStageRunner { stage in
        LineChart("Trend", series: stage == 0 ? old : new, height: 5, width: 30)
          .chartLegend(.hidden)
      }
      // The series match by label: the line of the first series is the same in both data
      // sets, so nothing moves, and the other series draws or goes at once.
      let rest = try runner.restingFrame(stage: 1)
      #expect(try runner.frames(after: .animated).allSatisfy { $0 == rest })
    }
  }

  @Test("A series animates while a series with a new label draws at once")
  func lineSeriesAddedWhileAnotherMoves() throws {
    // The first data set has one level line across the plot. The second has a new series
    // before it, on the left of the plot and lower, so the old line has to move to the right.
    let cpu = LineChartSeries("cpu", points: [.init(x: 2, y: 6), .init(x: 3, y: 6)], tone: .info)
    let memory = LineChartSeries(
      "mem", points: [.init(x: 0, y: 2), .init(x: 1, y: 2)], tone: .success)
    let runner = ChartStageRunner { stage in
      LineChart("Trend", series: stage == 0 ? [cpu] : [memory, cpu], height: 5, width: 30)
        .chartLegend(.hidden)
    }
    let rest = try runner.restingFrame(stage: 1)
    let change = try runner.change(.animated)
    let plots = change.frames.map(plot)
    // The new series is on the bottom row from the first frame.
    #expect(plots.allSatisfy { $0[4] == plot(rest)[4] })
    // The series with the old label starts as the old data drew it, across the top row, and
    // draws in from the left. A match by position would start the new series there.
    let drawn = plots.map { $0[0].count { $0.character != " " } }
    #expect(plots[0][0] == plot(change.before)[0])
    #expect(drawn.first == 23 && drawn == drawn.sorted(by: >) && distinctCount(drawn) > 2)
    #expect(change.frames.last == rest)
  }

  @Test("A day of a calendar heatmap keeps its intensity when the range moves")
  func calendarRangeMoves() throws {
    // Three weeks, and then the three weeks that start a week later. Day 10 changes from 2
    // to 8. Day 14 is 8 in both, so the scale stays.
    func days(_ range: Range<Int>, tenth: Double) -> [DateValue] {
      range.map { day in
        DateValue(
          chartAnimationDate(day: day), value: day == 10 ? tenth : day == 14 ? 8 : Double(day % 4))
      }
    }
    let runner = ChartStageRunner { stage in
      CalendarHeatmap(
        days: stage == 0 ? days(0..<21, tenth: 2) : days(7..<28, tenth: 8), weekStart: .monday,
        calendar: chartAnimationCalendar, showsMonthHeader: false, showsScaleLegend: false,
        label: { Text("Activity") }, summary: { Text("now") })
    }
    let rest = try runner.restingFrame(stage: 1)
    let frames = try runner.frames(after: .animated)
    // The grid starts on row 2, after 4 columns of day labels. Day 10 is a Thursday in the
    // first week of the new range: row 5, column 4.
    let changed = frames.compactMap { $0.cells[5][4].style?.backgroundColor }
    #expect(
      changed.count == frames.count && changed.first != changed.last && distinctCount(changed) > 4)
    // Every other day draws its own intensity in its new cell from the first frame. A match
    // by the position of a cell would step each cell from the day that it showed before.
    for frame in frames {
      for row in 2...8 {
        for column in 4...6 where !(row == 5 && column == 4) {
          #expect(frame.cells[row][column] == rest.cells[row][column])
        }
      }
    }
    #expect(frames.last == rest)
  }

  // MARK: - Missing and nonfinite data

  @Test("A sample that was a gap enters from the sample before it, and a new gap is not drawn")
  func sparklineGaps() throws {
    let runner = ChartStageRunner { stage in
      Sparkline("Traffic", values: stage == 0 ? [1, .nan, 8, 4] : [8, 4, .nan, 1])
    }
    let frames = try runner.frames(after: .animated)
    let rows = frames.map { $0.lines[2] }
    // On the first frame the second sample, which was a gap, is on the first sample. The
    // third sample is a gap from that frame on.
    #expect(rows.first == "▁▁ ▄")
    #expect(rows.allSatisfy { Array($0)[2] == " " })
    #expect(distinctCount(rows.map { Array($0)[0] }) > 2)
    #expect(distinctCount(rows.map { Array($0)[1] }) > 2)
    #expect(frames.last == (try runner.restingFrame(stage: 1)))
  }

  @Test(
    "A change to data with nonfinite values animates the finite marks and ends at a static render",
    arguments: [AnimatedChart.barChart, .columnChart, .stackedBarChart, .lineChart])
  func nonfiniteTarget(chart: AnimatedChart) throws {
    let runner = ChartStageRunner { stage in
      let hole: Double = stage == 0 ? 6 : .nan
      let blowup: Double = stage == 0 ? 3 : .infinity
      switch chart {
      case .lineChart:
        LineChart(
          "Trend",
          series: [
            .init(
              "cpu",
              points: [
                .init(x: 0, y: stage == 0 ? 0 : 9), .init(x: 1, y: hole),
                .init(x: 2, y: stage == 0 ? 9 : 0), .init(x: blowup, y: 4),
              ])
          ], height: 5, width: 30)
      case .columnChart:
        ColumnChart(
          "Load",
          entries: [.init("a", value: stage == 0 ? 1 : 8), .init("b", value: hole)],
          chartHeight: 6)
      case .stackedBarChart:
        StackedBarChart(
          "Mix",
          entries: [
            .init("a", value: stage == 0 ? 2 : 12, tone: .info),
            .init("b", value: hole, tone: .success),
          ], total: 16)
      default:
        BarChart(
          "Queues", entries: [.init("api", value: stage == 0 ? 2 : 16), .init("jobs", value: hole)]
        )
      }
    }
    let new = try runner.restingFrame(stage: 1)
    let change = try runner.change(.animated)
    #expect(change.frames.contains { $0 != change.before && $0 != new })
    #expect(change.frames.last == new)
  }

  // MARK: - Charts with no marks to animate

  @Test("A timeline and a legend have no marks: a change of their entries takes one step")
  func chartsWithoutMarks() throws {
    let timeline = ChartStageRunner { stage in
      Timeline(
        stage == 0
          ? [.init("Build", detail: "ok"), .init("Test")]
          : [.init("Compile", detail: "slow", tone: .warning), .init("Verify")])
    }
    #expect(try timeline.frames(after: .animated) == [try timeline.restingFrame(stage: 1)])

    let legend = ChartStageRunner { stage in
      Legend(
        "Series",
        items: stage == 0
          ? [.init("A", tone: .info), .init("B")] : [.init("C", tone: .success), .init("D")])
    }
    #expect(try legend.frames(after: .animated) == [try legend.restingFrame(stage: 1)])
  }

  @Test("The framework fades in a timeline entry and a legend item added inside an animation")
  func addedRowsFadeIn() throws {
    let timeline = ChartStageRunner { stage in
      Timeline(
        stage == 0
          ? [.init("Build"), .init("Test")] : [.init("Build"), .init("Test"), .init("Deploy")])
    }
    let timelineRest = try timeline.restingFrame(stage: 1)
    let timelineFrames = try timeline.frames(after: .animated)
    // The new entry is on row 3. It has its text and not yet its full color on these frames.
    #expect(
      timelineFrames.contains {
        $0.lines[3] == timelineRest.lines[3] && $0.cells[3] != timelineRest.cells[3]
      })
    #expect(timelineFrames.last == timelineRest)

    let legend = ChartStageRunner { stage in
      Legend(items: stage == 0 ? [.init("A")] : [.init("A"), .init("B", tone: .success)])
    }
    let legendRest = try legend.restingFrame(stage: 1)
    let legendFrames = try legend.frames(after: .animated)
    #expect(
      legendFrames.contains {
        $0.lines[1] == legendRest.lines[1] && $0.cells[1] != legendRest.cells[1]
      })
    #expect(legendFrames.last == legendRest)
  }

  // MARK: - Composition

  @Test("A chart with its animation disabled draws normally inside an author's representation")
  func insideAnAuthorRepresentation() throws {
    // In swift-tui 0.26.0 a view that animates inside the content of an author's
    // `accessibilityRepresentation` makes the framework paint the representation. A chart in
    // such content must have its animations disabled.
    let runner = ChartStageRunner { stage in
      VStack(alignment: .leading, spacing: 0) {
        AnimatedChartView(chart: .meter, stage: stage)
          .transaction { $0.disablesAnimations = true }
      }
      .accessibilityRepresentation { Text("Load, as the author describes it") }
    }
    let frames = try runner.frames(after: .animated)
    #expect(frames == [try runner.restingFrame(stage: 1)])
    #expect(frames.allSatisfy { frame in !frame.lines.contains { $0.contains("author") } })
  }

  @Test("The example of the Animating Chart Data article animates")
  func articleExample() throws {
    let host = try RunLoopTestHarness(size: .init(width: 30, height: 5)) { LoadPanel() }
    defer { host.shutdown() }
    #expect(host.lines[0].hasSuffix("20%"))
    #expect(filledCells(host.lines[1]) == 2)

    // The button is the first focusable view, so it has the focus.
    try host.press(KeyPress(.return))
    #expect(host.lines[0].hasSuffix("85%"))
    #expect(filledCells(host.lines[1]) == 2)

    let filled = try framesUntilRest(host).map { filledCells($0.lines[1]) }
    #expect(filled == filled.sorted())
    #expect(distinctCount(filled) > 3)
    #expect(filled.last == 10)
  }
}

/// The example of the "Animating Chart Data" article in the DocC catalog. Keep the two in step.
private struct LoadPanel: View {
  @State private var load = 20.0

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Meter("Load", value: load, total: 100)
      Button("Sample") {
        withAnimation(.easeInOut(duration: .milliseconds(400))) {
          load = 85
        }
      }
    }
  }
}
