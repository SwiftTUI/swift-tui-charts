import SwiftTUIViews

// Animating chart data.
//
// A chart draws its marks as glyphs that a `body` computes, so the framework
// has no value of its own to interpolate when the data changes. `ChartMarks`
// is the one view in this package that conforms to `Animatable`. Every chart
// with marks draws them through it. While an animation runs, the framework
// evaluates the body of `ChartMarks` again on every frame with interpolated
// `animatableData`.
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
// - `ChartMarks` holds the *mark geometry*: where the marks are, in plot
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
// `AnimatableArray` cannot interpolate two arrays of different lengths. The
// framework then gives the setter the old array on every frame. A sample
// whose length differs from the authored geometry is the geometry of other
// data, so `chartDrawnMarks` ignores it and the chart draws the new data at
// once.
//
// The accessibility data is inside `ChartMarks`, with the marks it stands
// for. In swift-tui 0.26.0, a view that the framework evaluates again on its
// own inside the content of `accessibilityRepresentation(representation:)`
// makes the framework paint the representation. A view that contains the
// modifier does not. `ChartMarks` therefore contains the modifier, and no
// view inside it conforms to `Animatable`.

/// The marks of a chart and the accessibility data that stands for them.
///
/// `geometry` is the mark geometry of the authored data. The framework interpolates it when
/// the data changes inside an animation. `marks` draws the marks. It gets the geometry of the
/// frame being drawn, or `nil` at rest, when the chart draws its authored geometry.
struct ChartMarks<Geometry: VectorArithmetic, Marks: View>: View, Animatable {
  private let geometry: Geometry
  private var sample: Geometry?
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

  /// The getter returns the geometry of the authored data. The setter records the geometry of
  /// one frame and leaves the authored geometry unchanged.
  nonisolated var animatableData: Geometry {
    get { geometry }
    set { sample = newValue }
  }

  var body: some View {
    marks(sample).accessibilityRepresentation {
      ChartDataView(records, title: title)
    }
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

/// The geometry that a chart draws for several marks, in the layout of `authored`, or `nil`
/// when the chart draws its authored geometry.
///
/// Each mark takes `1 + coordinates` numbers. The first is 1 for a mark that is present and 0
/// for a mark that the data omits, such as a gap in a line. The others are its coordinates in
/// plot units.
///
/// The result is `nil` at rest, and for a sample with another length: that sample belongs to
/// data with another number of marks.
///
/// A mark interpolates only when it is present before and after the change. Its presence is
/// then exactly 1 in every sample. A mark that the new data omits stays missing, and a mark
/// that was missing takes its authored coordinates at once. Marks that replace no marks were
/// all missing, so they draw at once too.
func chartDrawnMarks(
  _ sample: AnimatableArray<Double>?,
  authored: [Double],
  coordinates: Int
) -> [Double]? {
  let width = 1 + coordinates
  guard coordinates > 0, authored.count.isMultiple(of: width),
    let values = sample?.elements, values.count == authored.count, values != authored
  else {
    return nil
  }
  var marks = authored
  for start in stride(from: 0, to: authored.count, by: width)
  where authored[start] == 1 && values[start] == 1 {
    for index in (start + 1)..<(start + width) {
      marks[index] = chartDrawnFraction(values[index], authored: authored[index])
    }
  }
  return marks == authored ? nil : marks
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
