# Building Dashboards

## Overview

`SwiftTUICharts` provides charts for dense operational surfaces.

The views in this module work best when they are paired with:

- `GroupBox` and `Section` for framing
- `LabeledContent` for precise labels
- `ViewThatFits` or custom `Layout` for adapting between wide and narrow terminal widths

## Choosing A Chart

- If the user needs one current value, use `ProgressView` or ``Meter``.
- If tone changes matter at defined boundaries, use ``ThresholdGauge``.
- To compare multiple values directly, use ``BarChart`` or ``ColumnChart``.
- If a baseline or target is important, use ``ComparisonChart`` or
  ``BulletChart``.
- For compact trend summaries, use ``Sparkline`` or ``Timeline``.

## Layout Guidance

Terminal dashboards are narrow compared to pixel-based UIs. Prefer:

- short labels
- explicit widths when comparison matters
- summary text outside the chart when the chart body is already dense
- stacked layouts that degrade cleanly under reduced width

## Pointer Coordinates

Chart helper math follows the package-wide coordinate split. Plot bounds are
integer `CellRect` values from layout, and pointer or hover locations are
continuous cell-space `Point` values. Convert from the continuous point into a
domain value at the chart boundary. Keep the chart layout cell-denominated.
Then the same view works with cell-only pointer fallback.

## Calendars and time series

### Calendar heatmap

For daily activity over a long period, use ``CalendarHeatmap``. For example, it
can show commits or requests per day. Pass a flat array of `DateValue`. The
chart groups the values into a weekday-by-week grid.

```swift
CalendarHeatmap(
  "Activity",
  days: dailyCounts,
  weekStart: .monday
)
```

### Multi-series line chart

For continuous numeric or time-series data, use ``LineChart``. It can show one
or more series. A series can be `.line`, `.area`, or `.step`. The X-axis can
use numbers or dates through `.chartXAxis(.dates(...))`.

```swift
LineChart(
  "Tokens per Day",
  series: [
    .init("Opus 4.7", points: opus47, tone: .info),
    .init("Opus 4.6", points: opus46, tone: .success),
    .init("Haiku 4.5", points: haiku45, tone: .warning),
  ],
  height: 8
)
.chartXAxis(.dates(every: .week))
.chartYAxis(.values(count: 6, format: .number.notation(.compactName)))
.chartLegend(.bottom)
```

## Choosing the mark density

```swift
Sparkline(values: recent, height: 3)
LineChart(series: signals).chartLineMarkStyle(.octant)
HeatStrip(entries: loads, cellWidth: 1).chartHeatmapStyle(.halfBlocks)
ColumnChart(entries: changes, chartHeight: 6, baseline: 0, trackBackground: .black)
ColumnChart(entries: incoming, chartHeight: 6, mirrored: outgoing)
```

A sparkline has eight levels per row. ASCII hosts use five levels per row
(`_`, `.`, `-`, `=`, `#`). Use `ruleColumns` to identify sample positions such as
keyframe boundaries. A gap stays empty.

Line charts use elbows by default. The `.braille` and `.octant` mark styles
sample two columns and four rows in each cell. Octants require the legacy
glyph tier. Standard hosts substitute braille, and basic and ASCII hosts
use elbow marks. A missing point breaks the line in each style.

Heat strips and calendar heat maps sample a continuous background-color
ramp on true-color hosts. Half blocks put adjacent strip entries or two
successive weekdays in the upper and lower halves of each cell. An odd last
entry leaves the lower half blank. On indexed-color hosts, or when the user
requests color-independent cues, each value gets its own shade glyph.

Bar and column tips show eighths of a cell. ASCII uses whole cells. In a
stacked bar, one cell can show two segment colors. If three segments meet
in a cell, the first two supply the colors. Exact values remain in chart data.

A column chart normally compares magnitudes. Supply a baseline to draw
values above and below a shared axis. An opaque track background enables
fractional downward tips. With `mirrored`, the two arrays pair by position
and share a zero baseline. The first series rises and the second hangs below
the axis. Their chart data records use positive and negative values respectively.

## Parallel events

A timeline can branch and rejoin. Lane identifiers determine column order.
Use `laneColors` to give specific lanes stable colors.

```swift
Timeline([
  .init("Build", forks: [1]),
  .init("Test"),
  .init("Lint", lane: 1),
  .init("Ship", merges: [1])
], laneColors: [0: .cyan, 1: .green])
```
