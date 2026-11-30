import SwiftTUIViews

// Animating chart data.
//
// A chart draws its marks as glyphs that a `body` computes, so the framework
// has no value of its own to interpolate when the data changes. Every chart
// with marks draws them through `ChartMarks`, which puts them in a
// `ChartAnimatedMarks`: the one view in this package that conforms to
// `Animatable`. While an animation runs, the framework evaluates the body of
// that view again on every frame with interpolated `animatableData`.
//
// The chart and its marks have separate jobs:
//
// - The chart holds the *authored data*: the values, entries or series that
//   its author passed. The framework never writes to a chart. The title, the
//   summary, the value labels, the legend, the scale and the accessibility
//   data come from the authored data, so they report the new data from the
//   first frame of an animation. The header of a chart is outside
//   `ChartMarks`. Its label and summary are the author's own views, and the
//   framework does not evaluate them again while the marks move.
// - `ChartAnimatedMarks` holds the *mark geometry*: where the marks are, in plot
//   units from 0 through 1. The filled fraction of a track, the height of a
//   column and the position of a point in the plot are mark geometry. The
//   chart computes it from the authored data against the authored scale.
//
// The geometry of the authored data and the geometry of a frame are two
// values. The getter of `animatableData` returns the authored geometry. The
// setter stores the geometry of the frame apart, as the *sample*, and is its
// only writer. This is sound because of how the framework uses the property.
// It reads `animatableData` only from the view that the chart built, and
// keeps that as the target of the animation. An animation starts at the
// preceding target, or at the framework's own sample when a new target
// arrives in flight. The framework never reads the data back from a view it
// wrote a sample into. It calls the setter on a copy of the view, and only
// when the sample differs from the target. At rest there is no sample, and
// the chart draws its authored geometry.
//
// The scale does not interpolate. A domain, a maximum, a total, threshold
// bands, axis ticks and the baseline row follow the authored data at once,
// so no axis label shows a value between two data sets. The marks move in
// plot units, from where they were drawn to where the new data puts them.
// A mark cannot leave the plot: `chartDrawnFraction` confines every sample to
// the unit range. This also absorbs the overshoot of a spring.
//
// A chart with several marks gives the framework a `ChartMarkVector`, and
// not the framework's `AnimatableArray`. `AnimatableArray` cannot interpolate
// two arrays of different lengths: the framework then gives the setter the
// old array on every frame. A `ChartMarkVector` is 0 past its end, so the
// framework's `from + (to - from) * t` is defined for any two lengths, and a
// chart animates when the number of its marks changes. Each mark has a
// presence number before its coordinates, 1 for a mark and 0 for a gap:
//
// - A mark that both data sets have *stays*. Its presence is exactly 1 on
//   every frame, and its coordinates interpolate.
// - A mark that only the new data has *enters*. Its presence is the progress
//   of the animation. `ChartMarkEntry` names the three ways to draw it.
// - A mark that only the old data has is past the end of the authored
//   geometry, and its presence falls to 0. A chart does not draw it, except
//   that a line folds it into the last point that stays.
//
// Marks match by position. Where a position does not identify a part, a
// `ChartKeyedMarkVector` matches by key: the series of a line chart by their
// labels, and the weeks of a calendar heatmap by their dates.
//
// The framework completes an animation on the progress of its curve, and
// not on the distance between two vectors, so the type of the geometry does
// not change when a spring settles. On the frame after the last sample the
// framework gives the view its target and does not call the setter, so a
// chart at rest never holds the longer sample of a change that removed
// marks. A new target in flight starts from the sample of that frame,
// whatever its length, and the arithmetic of the vector gives a spring the
// velocity that it carries over.
//
// The accessibility data of a chart is a `ChartDataView`: a review with a
// stepper, buttons and a search field. It stands for the marks, but it is
// not their `accessibilityRepresentation(representation:)`. `ChartMarks`
// hides the marks from assistive technology and gives the review to an empty
// view that covers them. There are two reasons:
//
// - The framework resolves the content of a representation again whenever
//   the view that has the modifier is evaluated. The controls of the review
//   cost several times what the marks of a meter cost, on every frame.
// - In swift-tui 0.26.0, a view that the framework evaluates again on its own
//   inside the content that has the modifier makes the framework paint the
//   representation. The animated marks are such a view.

/// The marks of a chart and the accessibility data that stands for them.
///
/// `geometry` is the mark geometry of the authored data. The framework interpolates it when
/// the data changes inside an animation. `marks` draws the marks. It gets the geometry of the
/// frame being drawn, or `nil` at rest, when the chart draws its authored geometry.
///
/// The marks are hidden from assistive technology, and the review of the source data stands
/// for them. The review is beside the marks and not around them: it is the representation of
/// an empty view that covers the marks. The framework therefore evaluates the marks alone on
/// each frame of an animation, and not the controls of the review.
struct ChartMarks<Geometry: VectorArithmetic, Marks: View>: View {
  private let geometry: Geometry
  private let records: [ChartDataRecord]
  private let title: String
  private let marks: @MainActor (Geometry?) -> Marks

  init(
    geometry: Geometry,
    data records: [ChartDataRecord],
    title: String,
    @ViewBuilder marks: @escaping @MainActor (_ sample: Geometry?) -> Marks
  ) {
    self.geometry = geometry
    self.records = records
    self.title = title
    self.marks = marks
  }

  var body: some View {
    ChartAnimatedMarks(geometry: geometry, marks: marks)
      .accessibilityHidden(true)
      .overlay(alignment: .topLeading) {
        // The empty view has the size of the marks, so the review is laid out in the space
        // that the marks have.
        Text("")
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .accessibilityRepresentation {
            ChartDataView(records, title: title)
          }
      }
  }
}

/// The marks of a chart: the one view in this package that conforms to `Animatable`.
struct ChartAnimatedMarks<Geometry: VectorArithmetic, Marks: View>: View, Animatable {
  private let geometry: Geometry
  private var sample: Geometry?
  private let marks: @MainActor (Geometry?) -> Marks

  init(
    geometry: Geometry,
    marks: @escaping @MainActor (_ sample: Geometry?) -> Marks
  ) {
    self.geometry = geometry
    self.marks = marks
  }

  /// The getter returns the geometry of the authored data. The setter records the geometry of
  /// one frame and leaves the authored geometry unchanged.
  nonisolated var animatableData: Geometry {
    get { geometry }
    set { sample = newValue }
  }

  var body: some View {
    marks(sample)
  }
}

/// The fraction that a chart draws for one mark: the sample confined to the unit range, or
/// the authored fraction at rest.
///
/// A spring with bounce passes its target, so a sample can be below 0 or above 1. A sample
/// that is not finite gives the authored fraction.
func chartDrawnFraction(_ sample: Double?, authored: Double) -> Double {
  guard let sample, sample.isFinite else {
    return authored
  }
  return min(max(sample, 0), 1)
}

// MARK: - Geometry of several marks

/// The mark geometry of several marks: numbers that the framework can interpolate between
/// two data sets with different numbers of marks.
///
/// A vector stands for a sequence of numbers that is 0 past its end. Addition and subtraction
/// work position by position on the longer of two sequences, so `from + (to - from) * t` is
/// defined for any two lengths:
///
/// - A mark that both data sets have, at the same position, interpolates.
/// - A mark that only the new data has interpolates from zeros.
/// - A mark that only the old data has interpolates to zeros. The sample is then longer than
///   the geometry of the new data.
///
/// Two vectors that differ only in zeros at their ends are equal, so the arithmetic follows
/// the laws of `AdditiveArithmetic`: `a - a` equals `zero`.
struct ChartMarkVector: VectorArithmetic {
  private var values: [Double]

  init(_ values: [Double]) {
    self.values = values
  }

  static var zero: Self { .init([]) }

  /// The count of the numbers that the vector holds.
  var count: Int { values.count }

  /// The number at `position`, or 0 for a position past the end.
  subscript(position: Int) -> Double {
    values.indices.contains(position) ? values[position] : 0
  }

  /// The first `count` numbers. A position past the end of the vector gives 0.
  func prefix(_ count: Int) -> [Double] {
    (0..<max(0, count)).map { self[$0] }
  }

  private static func combining(
    _ lhs: Self, _ rhs: Self, _ operation: (Double, Double) -> Double
  ) -> Self {
    .init((0..<max(lhs.count, rhs.count)).map { operation(lhs[$0], rhs[$0]) })
  }

  static func + (lhs: Self, rhs: Self) -> Self {
    combining(lhs, rhs, +)
  }

  static func - (lhs: Self, rhs: Self) -> Self {
    combining(lhs, rhs, -)
  }

  static func == (lhs: Self, rhs: Self) -> Bool {
    (0..<max(lhs.count, rhs.count)).allSatisfy { lhs[$0] == rhs[$0] }
  }

  mutating func scale(by rhs: Double) {
    for index in values.indices {
      values[index] *= rhs
    }
  }

  var magnitudeSquared: Double {
    values.reduce(0) { $0 + $1 * $1 }
  }
}

/// The mark geometry of parts that have an identity of their own: the series of a line chart
/// by their labels, the weeks of a calendar heatmap by their dates.
///
/// A part that a vector does not hold is the zero vector, so the arithmetic matches the
/// parts of two data sets by key, whatever their order and their number.
struct ChartKeyedMarkVector<Key: Hashable & Sendable>: VectorArithmetic {
  private var vectors: [Key: ChartMarkVector]

  init(_ vectors: [Key: ChartMarkVector]) {
    self.vectors = vectors
  }

  static var zero: Self { .init([:]) }

  /// The vector of the part at `key`, or the zero vector for a part that is not held.
  subscript(key: Key) -> ChartMarkVector {
    vectors[key] ?? .zero
  }

  static func + (lhs: Self, rhs: Self) -> Self {
    .init(lhs.vectors.merging(rhs.vectors, uniquingKeysWith: +))
  }

  static func - (lhs: Self, rhs: Self) -> Self {
    var result = lhs.vectors
    for (key, vector) in rhs.vectors {
      result[key] = lhs[key] - vector
    }
    return .init(result)
  }

  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.vectors.allSatisfy { $0.value == rhs[$0.key] }
      && rhs.vectors.allSatisfy { $0.value == lhs[$0.key] }
  }

  mutating func scale(by rhs: Double) {
    for key in vectors.keys {
      vectors[key]?.scale(by: rhs)
    }
  }

  var magnitudeSquared: Double {
    vectors.values.reduce(0) { $0 + $1.magnitudeSquared }
  }
}

/// How a chart draws a mark that the new data has and the old data did not have.
///
/// The presence of such a mark is between 0 and 1 while the animation runs. It is the
/// progress of the animation.
enum ChartMarkEntry {
  /// At its authored geometry, at once. For marks that stand on their own: the bar of an
  /// entry, a cell, a day.
  case atOnce
  /// From zero. For marks that share one whole: a segment of a stacked track grows from
  /// nothing while the other segments make room.
  case fromZero
  /// From the nearest mark that stays, and together with it. For the marks of a series: a
  /// new sample starts on the last sample that stays, travels with it, and moves apart from
  /// it by the progress of the animation. The series extends from its end, and its marks keep
  /// their order on every frame.
  case fromStayingMark
}

/// The geometry that a chart draws for several marks, in the layout of `authored`, or `nil`
/// when the chart draws its authored geometry.
///
/// Each mark takes `1 + coordinates` numbers. The first is 1 for a mark that is present and 0
/// for a mark that the data omits, such as a gap in a line. The others are its coordinates in
/// plot units.
///
/// The marks of the sample and of the authored geometry match by position. A sample that is
/// longer than the authored geometry holds marks that the new data no longer has. Only its
/// first numbers are read here: see `chartExitingMarks`.
///
/// - A mark that is present before and after the change *stays*. Its presence is exactly 1 in
///   every sample, and it draws at its sampled coordinates.
/// - A mark that the new data omits is not drawn.
/// - A mark that is new, or was a gap, *enters* as `entering` says.
func chartDrawnMarks(
  _ sample: ChartMarkVector?,
  authored: [Double],
  coordinates: Int,
  entering: ChartMarkEntry = .atOnce
) -> [Double]? {
  let width = 1 + coordinates
  guard coordinates > 0, authored.count.isMultiple(of: width), let sample else {
    return nil
  }
  let values = sample.prefix(authored.count)
  guard values != authored else {
    return nil
  }
  let starts = stride(from: 0, to: authored.count, by: width)
  let staying = starts.filter { authored[$0] == 1 && values[$0] == 1 }

  var marks = authored
  // The staying mark before the mark at `start`, and else the first one after it.
  var anchor = staying.first
  for start in starts where authored[start] == 1 {
    if values[start] == 1 {
      anchor = start
      for offset in 1..<width {
        marks[start + offset] = chartDrawnFraction(
          values[start + offset], authored: authored[start + offset])
      }
      continue
    }
    switch entering {
    case .atOnce:
      break
    case .fromZero:
      for offset in 1..<width {
        marks[start + offset] = chartDrawnFraction(
          values[start + offset], authored: authored[start + offset])
      }
    case .fromStayingMark:
      guard let anchor else { break }
      let progress = chartDrawnFraction(values[start], authored: 1)
      for offset in 1..<width {
        let travel = authored[start + offset] - authored[anchor + offset]
        marks[start + offset] = chartDrawnFraction(
          values[anchor + offset] + travel * progress, authored: authored[start + offset])
      }
    }
  }
  return marks == authored ? nil : marks
}

/// The marks of a sample past the authored marks: the marks of a series that the new data no
/// longer has, on their way out. The result has the layout of `chartDrawnMarks`, with every
/// mark present, and is empty when no such mark is left.
///
/// Each of these marks travels from its old place to the last mark that stays, together with
/// that mark, so the series folds into its new end. Without a mark that stays there is
/// nothing to fold into, and the marks are not drawn.
func chartExitingMarks(
  _ sample: ChartMarkVector?,
  authored: [Double],
  coordinates: Int
) -> [Double] {
  let width = 1 + coordinates
  guard coordinates > 0, authored.count.isMultiple(of: width), let sample,
    sample.count > authored.count,
    let anchor = Array(stride(from: 0, to: authored.count, by: width)).last(where: {
      authored[$0] == 1 && sample[$0] == 1
    })
  else {
    return []
  }
  var marks: [Double] = []
  for start in stride(from: authored.count, to: sample.count - coordinates, by: width) {
    // The presence falls from 1 to 0, and the coordinates fall with it from the old place of
    // the mark to zeros. The rest of the way to the staying mark is its authored place.
    let presence = sample[start]
    guard presence.isFinite, presence > 0 else { continue }
    let remaining = min(presence, 1)
    marks.append(1)
    for offset in 1..<width {
      marks.append(
        chartDrawnFraction(
          sample[start + offset] + authored[anchor + offset] * (1 - remaining),
          authored: authored[anchor + offset]))
    }
  }
  return marks
}

/// The mark geometry of marks that are all present, each with one coordinate: 1, then the
/// fraction, for each mark.
func chartMarks(fractions: [Double]) -> [Double] {
  fractions.flatMap { [1, $0] }
}

/// The fractions of marks in the layout of `chartMarks(fractions:)`.
func chartFractions(marks: [Double]) -> [Double] {
  stride(from: 1, to: marks.count, by: 2).map { marks[$0] }
}
