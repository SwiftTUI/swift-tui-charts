import Foundation
import SwiftTUICharts
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

// Support for the chart animation suites.
//
// A chart animation test needs frames in flight, so it drives a scene on the
// framework's run loop with `RunLoopTestHarness`, on a clock the test owns.
// Nothing sleeps and nothing reads the wall clock. Accessibility data comes
// from the snapshot renderer the other suites use (`ContractTestRenderer`),
// stepped by frame instant under `animation(_:value:)`.

/// How a `ChartStageScene` moves to its next stage. The raw value is the key that does it.
enum ChartStageChange: Character, Sendable {
  /// Inside `withAnimation` with the animation of the scene.
  case animated = "a"
  /// A plain state write, in no animated transaction.
  case plain = "p"
  /// Inside `withAnimation(nil)`.
  case nilAnimation = "n"

  var key: KeyPress { KeyPress(.character(rawValue)) }
}

/// A scene that draws `chart(stage)` below a focused row that takes the keys of
/// `ChartStageChange`. The chart starts on the second row of the frame.
struct ChartStageScene<Chart: View>: View {
  @State private var stage: Int
  private let animation: Animation
  private let reducesMotion: Bool
  private let chart: (Int) -> Chart

  init(
    stage: Int,
    animation: Animation,
    reducesMotion: Bool,
    chart: @escaping (Int) -> Chart
  ) {
    _stage = State(wrappedValue: stage)
    self.animation = animation
    self.reducesMotion = reducesMotion
    self.chart = chart
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("stage")
        .focusable()
        .onKeyPress(.character(ChartStageChange.animated.rawValue)) { _ in
          withAnimation(animation) { stage += 1 }
          return .handled
        }
        .onKeyPress(.character(ChartStageChange.plain.rawValue)) { _ in
          stage += 1
          return .handled
        }
        .onKeyPress(.character(ChartStageChange.nilAnimation.rawValue)) { _ in
          withAnimation(nil) { stage += 1 }
          return .handled
        }
      chart(stage)
    }
    .environment(\.accessibilityPreferences.reduceMotion, reducesMotion)
  }
}

/// The frames of one change of a chart's data on the run loop.
struct ChartChangeFrames {
  /// The frame at rest before the change.
  var before: RasterSurface
  /// The frame that the change presents, then every later frame until no frame is armed.
  var frames: [RasterSurface]
}

/// A chart whose data depends on a stage, on a run loop that a test steps frame by frame.
@MainActor
struct ChartStageRunner<Chart: View> {
  /// Five frames long: the run loop renders an animation every 33 ms.
  static var linear: Animation { .linear(duration: .milliseconds(165)) }

  var size: CellSize
  var animation: Animation
  var reducesMotion: Bool
  var chart: (Int) -> Chart

  init(
    size: CellSize = .init(width: 48, height: 14),
    animation: Animation = linear,
    reducesMotion: Bool = false,
    @ViewBuilder chart: @escaping (Int) -> Chart
  ) {
    self.size = size
    self.animation = animation
    self.reducesMotion = reducesMotion
    self.chart = chart
  }

  /// A run loop that shows the chart at rest in `stage`.
  func harness(stage: Int = 0) throws -> RunLoopTestHarness<ChartStageScene<Chart>> {
    let animation = animation
    let reducesMotion = reducesMotion
    let chart = chart
    return try RunLoopTestHarness(size: size) {
      ChartStageScene(
        stage: stage, animation: animation, reducesMotion: reducesMotion, chart: chart)
    }
  }

  /// The frame of a scene that never showed any other stage: a static render of `stage`.
  func restingFrame(stage: Int) throws -> RasterSurface {
    let host = try harness(stage: stage)
    defer { host.shutdown() }
    return host.frame
  }

  /// Moves a scene at rest in `stage` to the next stage and records what the run loop presents.
  func change(_ change: ChartStageChange, from stage: Int = 0) throws -> ChartChangeFrames {
    let host = try harness(stage: stage)
    defer { host.shutdown() }
    let before = host.frame
    try host.press(change.key)
    return try ChartChangeFrames(before: before, frames: [host.frame] + framesUntilRest(host))
  }

  /// The frame that `change` presents, then every later frame until no frame is armed.
  func frames(after change: ChartStageChange, from stage: Int = 0) throws -> [RasterSurface] {
    try self.change(change, from: stage).frames
  }
}

/// Every frame that `host` presents from now until it has no frame armed.
@MainActor
func framesUntilRest<Content: View>(
  _ host: RunLoopTestHarness<Content>
) throws -> [RasterSurface] {
  var frames: [RasterSurface] = []
  while try host.advanceToNextWake() {
    frames.append(host.frame)
    try #require(frames.count < 400, "the scene did not come to rest")
  }
  return frames
}

/// A chart on the snapshot renderer, with its accessibility data, stepped by frame instant.
///
/// The chart is under `animation(_:value:)` with the stage as the value, so a render with a
/// new stage starts an animation at the instant of that render.
@MainActor
struct ChartSnapshotStepper<Chart: View> {
  private let renderer = ContractTestRenderer()
  private let identity: Identity
  private let proposal: ProposedSize
  private let chart: (Int) -> Chart

  init(
    _ name: String,
    proposal: ProposedSize = .init(width: 48, height: 14),
    @ViewBuilder chart: @escaping (Int) -> Chart
  ) {
    identity = testIdentity("ChartAnimation", name)
    self.proposal = proposal
    self.chart = chart
  }

  /// Renders `stage` on the retained graph at `milliseconds` after the first frame.
  func frame(stage: Int, at milliseconds: Int) -> RenderResult {
    renderer.render(
      chart(stage).animation(ChartStageRunner<Chart>.linear, value: stage),
      context: .init(identity: identity, invalidatedIdentities: [identity]),
      proposal: proposal,
      frameInstant: MonotonicInstant.zero.advanced(by: .milliseconds(milliseconds))
    )
  }

  /// A static render of `stage` on a graph that never showed any other stage.
  func restingFrame(stage: Int) -> RenderResult {
    ContractTestRenderer().render(
      chart(stage).animation(ChartStageRunner<Chart>.linear, value: stage),
      context: .init(identity: identity),
      proposal: proposal
    )
  }
}

/// The number of distinct values in `values`.
func distinctCount<Value: Equatable>(_ values: [Value]) -> Int {
  var distinct: [Value] = []
  for value in values where !distinct.contains(value) {
    distinct.append(value)
  }
  return distinct.count
}

/// The number of filled cells in a row of a track.
func filledCells(_ line: some StringProtocol) -> Int {
  // Whole-cell assertions use nearest-cell rounding, including partial tips.
  line.count { "▌▋▊▉█".contains($0) }
}

let chartAnimationCalendar: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(secondsFromGMT: 0)!
  return calendar
}()

/// Noon of the day `day` days after the reference date, which is a Monday.
func chartAnimationDate(day: Int) -> Date {
  Date(timeIntervalSinceReferenceDate: Double(day * 86_400 + 43_200))
}
