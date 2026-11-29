import SwiftTUICharts
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

// What every animating chart does when its data changes: with an animation, without one, and
// in what it reports while its marks move. `ChartAnimationBehaviorTests` covers a new target
// in flight, springs, and a change in the number of marks.
@MainActor
@Suite("Chart data changes animate")
struct ChartDataAnimationTests {
  private func runner(
    _ chart: AnimatedChart, reducesMotion: Bool = false
  ) -> ChartStageRunner<AnimatedChartView> {
    ChartStageRunner(reducesMotion: reducesMotion) { stage in
      AnimatedChartView(chart: chart, stage: stage)
    }
  }

  @Test(
    "An animated change draws frames between the two data sets and ends at a static render",
    arguments: AnimatedChart.allCases)
  func animatedChange(chart: AnimatedChart) throws {
    let runner = runner(chart)
    let new = try runner.restingFrame(stage: 1)
    let change = try runner.change(.animated)
    let old = change.before
    #expect(old != new)

    // The marks are in flight on these frames: they show neither data set.
    let between = change.frames.filter { $0 != old && $0 != new }
    #expect(between.count >= 2)
    #expect(change.frames.last == new)
    // The title and the summary are on the row below the focused row. They are the authored
    // ones on every frame.
    #expect(change.frames.allSatisfy { $0.cells[1] == new.cells[1] })
  }

  @Test(
    "An animation starts with the marks where the old data drew them",
    arguments: AnimatedChart.allCases)
  func firstFrame(chart: AnimatedChart) throws {
    // The two stages differ only in the marks, so the first frame of the animation is the
    // static render of the old data: the marks have not moved yet.
    let runner = ChartStageRunner { stage in MarksOnlyChartView(chart: chart, stage: stage) }
    let host = try runner.harness()
    defer { host.shutdown() }
    let old = host.frame
    let new = try runner.restingFrame(stage: 1)
    try host.press(ChartStageChange.animated.key)

    if let columns = MarksOnlyChartView.markColumns(of: chart) {
      let marks = { (frame: RasterSurface) in frame.cells.map { Array($0[columns]) } }
      #expect(marks(host.frame) == marks(old))
      #expect(marks(host.frame) != marks(new))
    } else {
      #expect(host.frame == old)
      #expect(host.frame != new)
    }
  }

  @Test(
    "A change with no animation, with a nil animation or under reduce motion takes one step",
    arguments: AnimatedChart.allCases)
  func unanimatedChange(chart: AnimatedChart) throws {
    let new = try runner(chart).restingFrame(stage: 1)
    #expect(try runner(chart).frames(after: .plain) == [new])
    #expect(try runner(chart).frames(after: .nilAnimation) == [new])
    #expect(try runner(chart, reducesMotion: true).frames(after: .animated) == [new])
  }

  @Test(
    "The accessibility data and the summary report the authored data while the marks move",
    arguments: AnimatedChart.allCases)
  func accessibilityInFlight(chart: AnimatedChart) {
    let stepper = ChartSnapshotStepper(chart.rawValue) { stage in
      AnimatedChartView(chart: chart, stage: stage)
    }
    let old = stepper.restingFrame(stage: 0)
    let new = stepper.restingFrame(stage: 1)

    _ = stepper.frame(stage: 0, at: 0)
    // The change arrives on this frame, and the animation of 165 ms starts at its instant.
    _ = stepper.frame(stage: 1, at: 33)
    let middle = stepper.frame(stage: 1, at: 33 + 99)
    #expect(middle.rasterSurface != old.rasterSurface)
    #expect(middle.rasterSurface != new.rasterSurface)

    let spoken = renderLinearAccessibilityOutput(middle.semanticSnapshot)
    #expect(spoken == renderLinearAccessibilityOutput(new.semanticSnapshot))
    #expect(spoken != renderLinearAccessibilityOutput(old.semanticSnapshot))
    let nodes = middle.semanticSnapshot.accessibilityNodes
    let authoredNodes = new.semanticSnapshot.accessibilityNodes
    #expect(nodes.map(\.label) == authoredNodes.map(\.label))
    #expect(nodes.map(\.properties) == authoredNodes.map(\.properties))
    #expect(nodes.map(\.control) == authoredNodes.map(\.control))

    let end = stepper.frame(stage: 1, at: 33 + 165 + 33)
    #expect(end.rasterSurface == new.rasterSurface)
  }

  @Test(
    "A chart under a transaction that disables animations takes the new data at once",
    arguments: [AnimatedChart.meter, .lineChart])
  func disabledTransaction(chart: AnimatedChart) throws {
    let runner = ChartStageRunner { stage in
      AnimatedChartView(chart: chart, stage: stage)
        .transaction { $0.disablesAnimations = true }
    }
    #expect(try runner.frames(after: .animated) == [try runner.restingFrame(stage: 1)])
  }

  // MARK: - Authored labels and the scale

  @Test("Bar value labels show the authored values on every frame")
  func barValueLabels() throws {
    let frames = try runner(.barChart).frames(after: .animated)
    #expect(frames.count > 2)
    for frame in frames {
      #expect(frame.lines[1].hasSuffix("max 16"))
      #expect(frame.lines[2].hasPrefix("api ") && frame.lines[2].hasSuffix(" 16"))
      #expect(frame.lines[3].hasPrefix("jobs ") && frame.lines[3].hasSuffix(" 4"))
    }
    // The bars are in flight while the labels already read the new values.
    #expect(distinctCount(frames.map { filledCells($0.lines[2]) }) > 2)
  }

  @Test(
    "The marker of a gauge, a bullet chart and a comparison chart travels cell by cell",
    arguments: [AnimatedChart.thresholdGauge, .bulletChart, .comparisonChart])
  func markersTravel(chart: AnimatedChart) throws {
    // Each cell of these tracks is a view in a branch that depends on the marker. Without
    // animated marks the marker jumps, and the framework fades the cells whose branch changed.
    let runner = runner(chart)
    let new = try runner.restingFrame(stage: 1)
    let change = try runner.change(.animated)
    let columns = change.frames.compactMap { frame in
      Array(frame.lines[2]).firstIndex { $0 == "◆" || $0 == "◇" }
    }
    #expect(columns.count == change.frames.count)
    #expect(distinctCount(columns) > 3)
    #expect(columns == columns.sorted() || columns == columns.sorted(by: >))
    // No cell fades: every frame draws the row in the colors of a frame at rest.
    let restingStyles = (change.before.cells[2] + new.cells[2]).map(\.style)
    #expect(
      change.frames.allSatisfy { frame in
        frame.cells[2].allSatisfy { restingStyles.contains($0.style) }
      })
  }

  @Test("Line chart axes follow the authored domain at once and show no value between")
  func lineChartAxes() throws {
    let runner = runner(.lineChart)
    let new = try runner.restingFrame(stage: 1)
    let change = try runner.change(.animated)
    // Rows 2 through 6 are the plot. The Y labels and the axis rule take 7 columns.
    let axisColumns = 0..<7
    #expect((2...6).contains { change.before.cells[$0][axisColumns] != new.cells[$0][axisColumns] })
    for frame in change.frames {
      for row in 2...6 {
        #expect(frame.cells[row][axisColumns] == new.cells[row][axisColumns])
      }
      // The axis rule, the X labels and the legend.
      #expect(Array(frame.cells[7...9]) == Array(new.cells[7...9]))
    }
    // The line moves inside the plot while the axes stand still.
    let plots = change.frames.map { frame in (2...6).map { Array(frame.cells[$0][7...]) } }
    #expect(distinctCount(plots) > 2)
  }

  @Test("Threshold bands are the scale of the gauge: a band change draws at once")
  func thresholdBandsFollowTheAuthoredData() throws {
    let runner = ChartStageRunner { stage in
      ThresholdGauge(
        "Heat", value: 40, total: 100,
        bands: [
          .init(upTo: stage == 0 ? 30 : 70, tone: .success), .init(upTo: 100, tone: .critical),
        ])
    }
    let new = try runner.restingFrame(stage: 1)
    let change = try runner.change(.animated)
    #expect(change.before != new)
    #expect(change.frames == [new])
  }
}
