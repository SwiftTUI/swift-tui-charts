# Animating Chart Data

Move the marks of a chart from one data set to the next.

## Overview

A chart draws a change of its data at once. Put the change inside an
animation, and the marks move instead: a bar grows, a marker travels along
its track, a line moves through its plot. Use `withAnimation(_:_:)` around
the change, or `animation(_:value:)` on the chart.

```swift
import SwiftTUI
import SwiftTUICharts

struct LoadPanel: View {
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
```

The track fills from 20% to 85% in 400 ms. The summary shows `85%` from the
first frame.

Animation needs SwiftTUI 0.23.0 or later. With an earlier release a chart
draws each change at once.

## What Animates

These charts move their marks:

- ``Meter``: the filled part of the track.
- ``ThresholdGauge``: the value marker.
- ``BulletChart``: the filled part of the track and the target marker.
- ``BarChart``, ``ColumnChart`` and ``HeatStrip``: the bar, the column or the
  cell of each entry.
- ``ComparisonChart``: the filled part of the track and the baseline marker
  of each entry.
- ``StackedBarChart``: the width of each segment.
- ``Sparkline``: the level of each sample.
- ``CalendarHeatmap``: the intensity of each day.
- ``LineChart``: the position of each point, in the line, area and step
  styles.

``Timeline``, ``Legend`` and ``ChartDataView`` have no marks. An entry that
you add to or remove from them inside an animation fades in or out, as any
view does.

## What Shows The New Data At Once

Only the marks move. Everything that names a value shows the new data from
the first frame of the animation:

- The title, the summary and the value labels.
- The accessibility data. ``ChartDataView`` reports the exact new values, and
  never a value between two data sets.
- The scale: the domain and the axis labels of a ``LineChart``, the maximum of
  a ``BarChart``, the total of a ``StackedBarChart``, the bands of a
  ``ThresholdGauge``.
- Tones.

The marks move in the plot, from the cell where the old data drew them to the
cell where the new data draws them. When the scale changes with the data, the
axis labels change at once and the marks travel to their new places.

## When The Number Of Marks Changes

A chart also animates between two data sets with different numbers of marks.
The marks that both data sets have move as before. They match by position:
the first bar with the first bar, the tenth sample with the tenth sample.
The other marks come and go in the way that fits the chart:

- ``BarChart``, ``ColumnChart``, ``HeatStrip`` and ``ComparisonChart``: a new
  entry draws at its value while its row, column or cell fades in. An entry
  that is gone fades out.
- ``StackedBarChart``: a new segment grows from nothing, and the other
  segments make room for it.
- ``Sparkline`` and ``LineChart``: a series grows from its end. New samples
  and points start on the last one that stays, and move to their places. The
  points of a line that are gone fold into the last point that stays.

Two charts match their parts by what they are, and not by position:

- ``LineChart`` matches its series by label. A series keeps its line when you
  add, remove or reorder other series. A series with a new label draws at
  once.
- ``CalendarHeatmap`` matches its days by date. When the range moves, each
  day keeps its intensity in its new cell, and only a day whose value changed
  steps to the new one.

A mark that the data omits is a gap: a sample or a point that is not finite,
or a day without data. A gap that gets a value enters as a new mark does. A
mark that becomes a gap is not drawn.

## Springs, Reduce Motion, And Charts That Hold Still

A spring with bounce passes its target and comes back. The marks follow it,
and stay inside their track or plot.

A change with no animation, `withAnimation(nil)` and reduce motion draw the
new data at once. To hold one chart still inside an animation, disable
animations for it:

```swift
Sparkline("Traffic", values: samples)
  .transaction { $0.disablesAnimations = true }
```

A chart evaluates its marks and its accessibility data on every frame of an
animation. Disable animations for a chart with a very large data set if the
frames take too long.

## Limits

- A chart in the rows of a lazy stack draws each change at once.
- With SwiftTUI 0.26.0, do not animate a chart that is inside the content of
  your own `accessibilityRepresentation(representation:)` or
  `accessibilityChildren(children:)`. The framework then paints the
  representation over the chart. Disable animations for a chart in that
  position.
