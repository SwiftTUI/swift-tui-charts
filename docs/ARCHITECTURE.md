# Architecture

`swift-tui-charts` ships one Swift module, `SwiftTUICharts`, built entirely
on the public `SwiftTUIViews` authoring surface of
[`swift-tui-core`](https://github.com/SwiftTUI/swift-tui-core). The separate Gallery package builds
`chart-gallery`, an executable that shows every chart. See
[The gallery](#the-gallery).

## The boundary

- Every chart is an ordinary `View` with a compositional `body`: `VStack`,
  `HStack`, `Text`, `ForEach`, `Spacer`, and public style/metadata modifiers.
- The package names **no** framework-internal API. There is no
  `PrimitiveView`/`ResolvableView` conformance, no `ResolveContext`, and no
  package-access lowering anywhere in this repository.
- The single dependency of the library target is the `SwiftTUIViews` product
  from `swift-tui-core` at `1.0.0-alpha.13`. The library tests use
  `SwiftTUIRuntime` and `SwiftTUITestSupport` from core. Only the Gallery
  package needs the `SwiftTUI` launcher. The `SwiftTUIViews` product re-exports
  `SwiftTUICore`. `SwiftTUICore` re-exports `SwiftTUIGraph` and
  `SwiftTUIPrimitives`. Thus, `import SwiftTUIViews` also provides the value
  vocabulary (`Color`, `AnyShapeStyle`, `SemanticMetadata`, and geometry
  types).
- `Exports.swift` re-exports `SwiftTUIViews`, so a consumer's
  `import SwiftTUICharts` also provides the authoring surface. This behavior
  matches the former module in `swift-tui`.

## Source layout

One file per chart family (`BarChart.swift`, `LineChart.swift`, …) plus:

- `ChartModels.swift`: the shared entry/value model types.
- `ChartChromeSupport.swift`: `BannerTone` and tone→style mapping.
- `ChartCommonSupport.swift`: the shared header, accessibility metadata,
  and the timeline/legend row renderers.
- `ChartMetricFormatting.swift`: chart-local metric/track formatting that
  mirrors the framework's built-in metric controls for output parity.
- `ChartAnimationSupport.swift`: `ChartMarks`, the view that animates the
  marks of a chart, and the rules for drawing a sampled frame. See
  [Animation](#animation).
- `*Support.swift`: per-family layout math, kept pure and unit-testable.
- `LineChart*.swift`: domain, axes, tick, rasterization, and composition
  support for the line-chart family.

Line-chart plots use one public rich `Text` value per row. Adjacent cells with
the same semantic foreground style form a text run; axes and legends retain
their ordinary view composition. Plot cells therefore do not each require a
view identity. `DenseDashboardQualificationTests` preserves the preceding
cell-view output across all five terminal profiles at 80×24 and 160×60, with
1/8/32 series, and checks the accessible summary and a bounded graph size.

## The gallery

`Gallery/Sources/ChartGallery/` builds `chart-gallery`, a terminal app. It shows each
chart with a line that describes it and the code that builds it. The gallery
uses the public API of `SwiftTUICharts` and the `SwiftTUI` product only, as an
application does.

- `GalleryChart` is the catalog. It has one case for each chart view, and one
  for each `LineChartSeriesStyle`. The raw value of a case is its name on the
  command line. `ChartDataView` has no entry: it is the review of the source
  data behind every chart, with controls of its own, and not a chart.
- `GalleryChartView` builds the chart of an entry from a `Reading`.
  `ChartStage` draws that chart in the middle of a background of a fixed size,
  56 by 14 cells unless a size is given. The stage sets its own colors and
  reads nothing from the screen around it, so it renders on its own:
  `ChartStage(chart: .barChart, dataset: 1)`. Every chart fits in 52 by 12
  cells with every reading.
- `Microgrid` holds the data: three readings from the log of an island
  microgrid. Every value is written in the source or computed from the position
  of a sample with addition, multiplication, division and rounding. Nothing is
  random and nothing reads a clock, so each run draws the same charts on each
  platform. The number of entries, samples and points differs between the
  readings.
- `GalleryScreen` is the screen: the list, the name of the chart and of the
  reading, the description, the stage, the code and the keys. The up and down
  arrows browse. Space or a click on the stage moves the chart to the next
  reading inside `withAnimation`. The chart keeps its place in the view tree,
  so a chart view that conforms to `Animatable` animates to the new values,
  and a chart view that does not changes in one frame.

The code on the screen is `GalleryChart.code`. It is a copy of the lines below
the `// snippet:` comment for the entry in `ChartStage.swift`, which are the
lines that build the chart. `GalleryTests` compares the two for each entry.

A chart takes its colors from semantic styles such as `.tint`, `.success` and
`.separator`, and the framework derives those from the colors of the terminal.
The gallery has a background of its own, so it sets the `terminalAppearance`
environment value for its views to an appearance with that background. The
charts then have the same contrast in a terminal of any colors.

The screen fills the terminal. At 80 by 24 the stage has its standard size, and
the code has six rows below the stage and the list. The stage takes the rows
that a taller terminal adds. The list is left out of a terminal narrower than
76 columns, which has no room for it beside a whole chart. In a terminal
shorter than 24 rows the stage keeps the rows of the chart, `GalleryChart.height`.
The description goes first and then lines of the code, so the tallest chart
stays whole down to 15 rows. A terminal narrower than 54 columns, or one with
fewer rows than the chart has, cuts the chart at its right or its bottom edge.

## Accessibility

Every chart supplies a bounded `ChartDataView` semantic representation retaining
source values and relationships. Headers preserve authored names. See
[accessible chart data](ACCESSIBILITY.md) for review controls and custom graphics.
`ChartColorPolicy.swift` supplies visible tone words; selected color preferences
also expand stacked/threshold charts and split multi-series plots into labeled
small multiples on a common scale.

## Animation

A chart animates a change of its data when the change happens inside an
animation: `withAnimation`, `animation(_:value:)`, or a transaction that
carries an animation. A change with no animation, `withAnimation(nil)`, a
transaction that disables animations and reduce motion draw the new data at
once.

### Which charts animate

| Chart | Animates | Mark geometry that the framework interpolates |
| --- | --- | --- |
| `Meter` | Yes | The filled fraction of the track. |
| `ThresholdGauge` | Yes | The position of the value marker along the track. |
| `BulletChart` | Yes | The filled fraction of the track and the position of the target marker. |
| `BarChart` | Yes | The filled fraction of each entry's track. |
| `ColumnChart` | Yes | The fraction of the chart height that each column reaches. |
| `HeatStrip` | Yes | The intensity of each cell. The cell steps through the intensity glyphs. |
| `ComparisonChart` | Yes | The filled fraction and the position of the baseline marker of each entry. |
| `StackedBarChart` | Yes | The share of the track that each segment takes, and the share that stays unfilled. |
| `Sparkline` | Yes | The level of each sample. |
| `CalendarHeatmap` | Yes | The intensity of each day. |
| `LineChart` (line, area, step) | Yes | The position of each point in the plot. |
| `Timeline` | No | None. The entries are rows of text. |
| `Legend` | No | None. The items are labels. |
| `ChartDataView` | No | None. The view is a review of the exact source values. |

No chart interpolated its marks through the views it is composed of. The
framework did, and does, two related things by itself:

- A row, an item or a cell that a data change adds or removes inside an
  animation fades in or out with the framework's insertion and removal
  transition. This is all that a `Timeline` and a `Legend` do, and it is what
  a new row of a `BarChart` does.
- The tracks of `ThresholdGauge`, `BulletChart` and `ComparisonChart` have a
  view for each cell. Without animated marks, the framework fades the cells
  whose glyph changed while the marker jumps to its new cell.

A tone is a category. The framework does not interpolate between the semantic
styles that tones resolve to, so a tone change draws at once.

### Authored data and mark geometry

Each chart with marks draws them through `ChartMarks`, which puts them in a
`ChartAnimatedMarks`. That view is the only one in the package that conforms
to `Animatable`. Both are internal, so the public API has no animation
declarations.

- The chart holds the **authored data**: the values, entries or series that
  its author passed. The framework never writes to a chart. The title, the
  summary, the value labels, the legend, the scale and the accessibility data
  come from the authored data. They show the new data from the first frame
  of an animation, and the accessibility data never reports a value between
  two data sets.
- `ChartAnimatedMarks` holds the **mark geometry**: where the marks are, in plot units
  from 0 through 1. The chart computes the geometry from the authored data
  against the authored scale.

The getter of `ChartAnimatedMarks.animatableData` returns the geometry of the
authored data. The setter stores the geometry of one frame apart from it, as
the **sample**, and is the only writer of the sample. The marks draw from the
sample when there is one. This is sound because of how the framework uses
the property:

- The framework reads `animatableData` only from the view that the chart
  built. That value is the target of the animation.
- An animation starts at the preceding target. When a new target arrives in
  flight, the animation continues from the framework's own sample. The
  framework never reads the data back from a view that it wrote a sample
  into.
- The framework calls the setter on a copy of the view, and only when the
  sample differs from the target. At rest there is no sample, and a chart
  draws exactly what it drew before it could animate.

The framework evaluates only `ChartAnimatedMarks` on each frame of an
animation. The header of a chart is outside it: the label and the summary
are the author's own views. The accessibility data is outside it too.
`ChartMarks` hides the marks from assistive technology and gives the
`ChartDataView` of the chart to an empty view that covers the marks, as its
accessibility representation. The review starts at the marks' origin and
receives their size as a proposal. Its controls use their natural sizes and
can wrap or require more space than a very narrow track. The accessibility
tree has one more unnamed group around the review. See
[Limits](#limits) for the two reasons.

### The scale follows the authored data

A domain, a maximum, a total, the threshold bands of a gauge, axis ticks,
axis labels and the baseline row are the scale of a chart. The scale does not
interpolate. It follows the authored data at once, so an axis label never
shows a value between two data sets.

The marks interpolate in plot units and not in data units. A mark moves from
the cell where the old data drew it to the cell where the new data draws it,
so the first frame of an animation shows the marks where they were. Marks
that interpolate in data units against the new scale would jump on that
frame whenever the scale changes.

### A change in the number of marks

A chart animates between two data sets with different numbers of marks. The
framework's `AnimatableArray` cannot do this: it has no difference between
arrays of two lengths, so the framework gives the setter the old array on
every frame. The geometry of a chart with several marks is a
`ChartMarkVector` instead. It stands for a sequence that is 0 past its end,
and adds and subtracts position by position on the longer of two sequences.
The framework's `from + (to - from) * t` is then defined for any two lengths.

Each mark has a presence number before its coordinates: 1 for a mark and 0
for a gap. The numbers of a mark that one data set does not have are zeros,
so the presence of that mark is between 0 and 1 while the animation runs.
`chartDrawnMarks` reads three cases from it:

- A mark that both data sets have **stays**. Its presence is exactly 1 on
  every frame, and it draws at its sampled coordinates.
- A mark that only the new data has, or that was a gap, **enters**. Its
  presence is the progress of the animation.
- A mark that only the old data has is past the end of the authored geometry.
  The sample is then longer than the authored geometry, and a chart reads
  the marks that the new data still has from its first numbers. Labels, tones
  and identity come from the new data on every frame.
- A mark that is a gap in the new data is not drawn. A gap is a sparkline
  sample or a line point that is not finite, or a day without data.

How a mark enters depends on what the mark is:

| Chart | Marks match by | A mark that enters | A mark that the new data no longer has |
| --- | --- | --- | --- |
| `BarChart`, `ColumnChart`, `HeatStrip`, `ComparisonChart` | Position of the entry | Draws at once. The framework fades its views in. | Is not drawn. The framework fades its views out. |
| `StackedBarChart` | Position of the entry | Grows from nothing. | Is not drawn. The other segments grow into its cells. |
| `Sparkline` | Position of the sample | Starts on the last sample that stays and moves to its level. | Is not drawn. |
| `LineChart` | Label of the series, then position of the point | Starts on the last point that stays, travels with it, and moves apart from it. | Folds into the last point that stays. |
| `CalendarHeatmap` | Date of the day | Draws at once. | Is not drawn. |

The reasons:

- An entry of a bar chart, a column chart, a heat strip or a comparison
  chart has a row, a column or a cell of its own. That place on the screen
  cannot move, so the position is the identity that keeps each place
  changing smoothly. The label and the value of the place change at once.
  A new entry has no mark to come from, so it draws at its value.
- The segments of a stacked track share its cells. A new segment that drew
  at once would push the other segments aside on the first frame. It grows
  from nothing instead, and the others make room.
- The samples of a sparkline and the points of a line are a series. A new
  one extends the series from its end: it starts on the last one that stays
  and moves apart from it by the progress of the animation. The points keep
  their order on every frame, so the line never doubles back. On the first
  frame the line is exactly where the old data drew it.
- The series of a line chart share one plot and differ by tone. A match by
  position would hand the line of a removed first series to the series after
  it. The series match by label, so a series keeps its line when other series
  are added, removed or reordered. A series with a new label draws at once.
  Series with one label match in their order.
- A cell of a calendar heatmap shows another day when the range moves. A
  match by position would step every cell from the day that it showed
  before. The geometry holds each week under the day number of its first
  day, so a day matches itself. A day whose value did not change does not
  animate when the range moves.

The framework behaves as follows with these vectors
(`AnimationController.swift` and `Animation.swift` in `swift-tui` 0.26.0):

- An animation completes on the progress of its curve. The spring solver
  decides when a spring has settled from that progress alone, so the length of
  a vector plays no part.
- On the frame after the last sample, the framework gives the view its
  target and does not call the setter. A chart at rest never holds the
  longer sample of a change that removed marks.
- A new target in flight starts from the sample of that frame, whatever its
  length. The vector that results is as long as the longest of the three
  data sets. A mark that all of them have keeps a presence of exactly 1 and
  continues from where it is on screen.
- The velocity that a spring carries into a new target is a projection of
  one difference of vectors on another. Both are defined for any lengths.

### Overshoot and nonfinite data

A spring with bounce samples values beyond its two ends. `chartDrawnFraction`
confines every sampled fraction to the range from 0 through 1, so a track
never grows past its width, a column never passes the chart height and a
point never leaves the plot. The shares of a stacked track are scaled when
their sum passes 1.

Nonfinite data draws as it did before. The mark geometry of nonfinite data is
finite: it holds the fraction that the chart draws for the value, or a gap.

### Limits

- The marks of a chart are evaluated on every frame of an animation. To hold
  a chart still, apply `.transaction { $0.disablesAnimations = true }` to it.
- The framework resolves the content of an accessibility representation again
  whenever the view that has the modifier is evaluated. In a release build of
  `swift-tui` 0.26.0, the controls of a `ChartDataView` cost about 6.5 ms for
  each such evaluation, against 0.5 ms for the track of a meter. This is the
  first reason why the review is not the representation of the marks.
- The framework does not animate an `Animatable` view in the rows of a lazy
  stack. A chart in such a row draws each change at once.
- In `swift-tui` 0.26.0, a view that the framework evaluates again on its own
  inside the content of `accessibilityRepresentation(representation:)` or
  `accessibilityChildren(children:)` makes the framework paint the
  representation. The animated marks are such a view. This is the second
  reason why the review is not the representation of the marks. The fault
  also affects a chart that an author puts inside such content of their own:
  while that chart animates, the framework paints the author's
  representation. Disable the animations of a chart in that position.

## Tests

- Pure math suites (`LineChartDomainTests`, `ChartCoordinateConversionTests`,
  …) exercise the support functions directly via `@testable import`.
- `ChartSurfaceRenderTests` pins the user-visible glyph contract through the
  public one-shot renderer.
- `ChartRenderedTextFixtureTests` compares 15 chart cases across 5 terminal
  capability profiles with checked-in rendered fixtures
  (`Tests/SwiftTUIChartsTests/Fixtures/`).
- `ChartAccessibilityTests` pins assistive output through
  `SwiftTUITestSupport`'s linear accessibility helper.
- The `FrameworkStress*` suites exercise retained-render churn. Each generation
  renders under a retained graph. The suites compare its raster and semantics
  with a fresh render.
- `ChartDataAnimationTests` and `ChartAnimationBehaviorTests` step every
  animating chart frame by frame on the framework's run loop, with
  `SwiftTUITestSupport`'s `RunLoopTestHarness` and a virtual clock.
  `ChartMarkGeometryTests` covers the mark geometry and the rules for a
  sampled frame as pure functions.
- `GalleryTests` drives the gallery on the run loop with `RunLoopTestHarness`:
  keys, clicks and resizes go through the input dispatch of the framework, and
  the tests read the frames that the run loop presents. The suite also checks
  the catalog against the public API baseline, and the code of each entry
  against the source that builds its chart.

## Numeric input boundaries

Line and sparkline samples with NaN or infinite coordinates are gaps. Only
finite samples determine their domain; line connectors do not cross missing
samples. Line and step samples retain authored order, including descending
and duplicate X values. In the default elbow style, consecutive samples that
fall in one plot cell draw as one sample. Within the chart's domain, a series with an exact duplicate, or
with a sample that quantizes into its predecessor's cell, draws the same
raster as the series without that sample. A sample that sets the domain's
extreme still sets it, so removing such a sample rescales the plot. Finite
domain interpolation remains valid even when the difference
between its endpoints would overflow `Double`.

The default elbow style draws at cell resolution. The braille and octant
styles sample a 2 × 4 grid per cell where the terminal supports them.

A step series holds its level to the next sample column. At a change of level,
rounded corners (`╭`, `╮`, `╰`, `╯`) join the horizontal and vertical strokes
in that column. A sample on the same level continues the horizontal stroke
(`─`). The final level extends to the right edge of the plot. A gap ends the
preceding level in its own sample cell.

Progress-style charts treat nonfinite values or totals as zero contribution.
Large finite metric labels use scientific notation when an integer conversion
would overflow. Stacked widths normalize finite weights before summing them;
zero and missing segments receive no cells. An explicit total larger than
the observed sum retains unfilled track capacity after rounding.

Axis tick generation is bounded by plot resolution, with at most one numeric
tick per cell. Numeric axes with two or more cells keep a minimum of two
endpoint ticks; a one-cell numeric axis has a single tick, the X lower bound or
the Y upper bound. Zero, negative, and nonfinite numeric strides use the
automatic count. Calendar ticks remain aligned to the requested boundary and
are thinned across the full domain at the available horizontal resolution.


## Snapshot test contract

View tests use the `ContractTestRenderer` / `ContractTestContext` adapter over
`SwiftTUITestSupport`'s supported Testing facade (`swifttui.swift-host/1`).
It returns committed raster/semantic snapshots and accepts identity, environment
and invalidation inputs. Private phase trees and graph mutation are outside the
contract. Diagnostic counts are instrumentation, not fixed performance promises.
The native manifest selects the public `1.0.0-alpha.13` tag of `swift-tui-core` over
HTTPS. No coordination checkout or compile-time flag is needed.
