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
        #expect(track.count == 12 && track.allSatisfy { $0 == "█" || $0 == "─" })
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
    #expect(stackedFrames.allSatisfy { $0.lines[2] == String(repeating: "█", count: 16) })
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
        #expect(frame.cells[row][29...] == new.cells[row][29...])
      }
      #expect(Array(frame.cells[7...]) == Array(new.cells[7...]))
    }
    #expect(lineFrames.last == new)
  }

  // MARK: - A change in the number of marks

  @Test("The bars that stay take the new data at once when an entry is added or removed")
  func barCountChange() throws {
    let two: [BarChartEntry] = [.init("api", value: 2), .init("jobs", value: 8)]
    let three: [BarChartEntry] = [
      .init("api", value: 16), .init("jobs", value: 4), .init("new", value: 9),
    ]
    for (old, new) in [(two, three), (three, two)] {
      let runner = ChartStageRunner { stage in
        BarChart("Queues", entries: stage == 0 ? old : new)
      }
      let rest = try runner.restingFrame(stage: 1)
      let frames = try runner.frames(after: .animated)
      // The header and the first two rows draw the new data from the first frame: no bar is
      // in flight.
      #expect(frames.allSatisfy { $0.cells[1...3] == rest.cells[1...3] })
      #expect(frames.last == rest)
    }
  }

  @Test("Bars that replace no bars draw at their values")
  func barsFromNoEntries() throws {
    let runner = ChartStageRunner { stage in
      BarChart(
        "Queues", entries: stage == 0 ? [] : [.init("api", value: 16), .init("jobs", value: 8)])
    }
    let rest = try runner.restingFrame(stage: 1)
    let frames = try runner.frames(after: .animated)
    // The framework fades the new rows in, so the first frame does not show them yet. From
    // the second frame on the bars have their final lengths.
    #expect(frames.count > 2)
    #expect(frames.dropFirst().allSatisfy { $0.lines[2...3] == rest.lines[2...3] })
    #expect(frames.last == rest)
  }

  @Test("A sparkline takes a series of another length at once")
  func sparklineCountChange() throws {
    for (old, new): ([Double], [Double]) in [
      ([1, 2, 3, 4, 6, 8], [8, 6, 4, 3, 2, 1, 5]), ([], [8, 6, 4]),
    ] {
      let runner = ChartStageRunner { stage in
        Sparkline("Traffic", values: stage == 0 ? old : new)
      }
      let rest = try runner.restingFrame(stage: 1)
      #expect(try runner.frames(after: .animated).allSatisfy { $0 == rest })
    }
  }

  @Test("A change during the animation of a count change continues from the old marks")
  func changeAfterCountChange() throws {
    // The framework cannot interpolate a count change, and runs its animation from the old
    // geometry of 6 samples without moving. A new target in flight continues from there.
    let six: [Double] = [1, 2, 3, 4, 6, 8]
    let seven: [Double] = [8, 6, 4, 3, 2, 1, 5]

    // Seven other samples: the count differs from the old geometry again, so they draw at once.
    let sameCount = ChartStageRunner { stage in
      Sparkline("Traffic", values: [six, seven, [1, 5, 2, 8, 3, 6, 4]][min(stage, 2)])
    }
    let first = try sameCount.harness()
    defer { first.shutdown() }
    try first.press(ChartStageChange.animated.key)
    try first.advance(by: .milliseconds(66))
    try first.press(ChartStageChange.animated.key)
    let rest = try sameCount.restingFrame(stage: 2)
    #expect(first.frame == rest)
    #expect(try framesUntilRest(first).allSatisfy { $0 == rest })

    // Six samples again: they animate from the marks of the first six samples.
    let oldCount = ChartStageRunner { stage in
      Sparkline("Traffic", values: [six, seven, [8, 1, 6, 2, 4, 3]][min(stage, 2)])
    }
    let second = try oldCount.harness()
    defer { second.shutdown() }
    let oldMarks = second.lines[2]
    try second.press(ChartStageChange.animated.key)
    try second.advance(by: .milliseconds(66))
    try second.press(ChartStageChange.animated.key)
    #expect(second.lines[2] == oldMarks)
    let frames = try framesUntilRest(second)
    #expect(distinctCount(frames.map { $0.lines[2] }) > 2)
    #expect(frames.last == (try oldCount.restingFrame(stage: 2)))
  }

  @Test("A line chart takes another number of series at once")
  func lineSeriesCountChange() throws {
    func series(_ name: String, _ levels: [Double]) -> LineChartSeries {
      .init(name, points: levels.enumerated().map { .init(x: Double($0.offset), y: $0.element) })
    }
    let runner = ChartStageRunner { stage in
      LineChart(
        "Trend",
        series: stage == 0
          ? [series("cpu", [0, 1, 2, 3])]
          : [series("cpu", [3, 2, 1, 0]), series("mem", [1, 3, 0, 2])],
        height: 5, width: 30
      ).chartLegend(.hidden)
    }
    let rest = try runner.restingFrame(stage: 1)
    #expect(try runner.frames(after: .animated).allSatisfy { $0 == rest })
  }

  @Test("A series whose number of points changes draws at once while the other animates")
  func linePointCountChange() throws {
    func series(_ name: String, _ levels: [Double], tone: BannerTone) -> LineChartSeries {
      .init(
        name, points: levels.enumerated().map { .init(x: Double($0.offset), y: $0.element) },
        tone: tone)
    }
    // The first series keeps its 4 points. The second gets a fifth point.
    let runner = ChartStageRunner { stage in
      LineChart(
        "Trend",
        series: [
          series("cpu", stage == 0 ? [0, 0, 0, 0] : [8, 8, 8, 8], tone: .info),
          series("mem", stage == 0 ? [4, 4, 4, 4] : [2, 2, 2, 2, 2], tone: .success),
        ],
        height: 5, width: 30
      ).chartLegend(.hidden)
    }
    let rest = try runner.restingFrame(stage: 1)
    let frames = try runner.frames(after: .animated)
    // Each series is a level line on one row of the plot, in its own tone: the first on the
    // top row, which is row 2 of the frame, and the second on the bottom row, which is row 6.
    let cpuStyle = try #require(rest.cells[2][7...].first { $0.character == "─" }?.style)
    let memoryStyle = try #require(rest.cells[6][7...].first { $0.character == "─" }?.style)
    #expect(cpuStyle != memoryStyle)
    func rows(_ frame: RasterSurface, where isSeries: (RasterCell) -> Bool) -> [Int] {
      (2...6).filter { row in
        frame.cells[row][7...].contains { $0.character != " " && isSeries($0) }
      }
    }
    // The second series is on its new row from the first frame.
    #expect(frames.allSatisfy { rows($0) { $0.style == memoryStyle } == [6] })
    // The first series moves up from the bottom row.
    #expect(distinctCount(frames.map { frame in rows(frame) { $0.style == cpuStyle } }) > 2)
    #expect(frames.last == rest)
  }

  // MARK: - Missing and nonfinite data

  @Test("A sample that was a gap or becomes a gap takes its new state at once")
  func sparklineGaps() throws {
    let runner = ChartStageRunner { stage in
      Sparkline("Traffic", values: stage == 0 ? [1, .nan, 8, 4] : [8, 4, .nan, 1])
    }
    let frames = try runner.frames(after: .animated)
    let rows = frames.map { Array($0.lines[2]) }
    // The second sample was a gap: it draws its new level from the first frame.
    #expect(rows.allSatisfy { $0[1] == "▄" })
    // The third sample becomes a gap from the first frame.
    #expect(rows.allSatisfy { $0[2] == " " })
    // The first and the last sample are present on both sides and move.
    #expect(distinctCount(rows.map { $0[0] }) > 2)
    #expect(distinctCount(rows.map { $0[3] }) > 2)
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
