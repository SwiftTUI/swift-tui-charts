# SwiftTUI Charts

![Swift 6.4](https://img.shields.io/badge/Swift-6.4-F05138?logo=swift&logoColor=white)
![Platforms](https://img.shields.io/badge/platforms-macOS%2015%2B%20%C2%B7%20Linux%20%C2%B7%20WASI-1E90FF)
![Status](https://img.shields.io/badge/status-1.0.0--alpha.12-DAA520)
![License](https://img.shields.io/badge/license-MIT-3DA639)

Charts for SwiftTUI apps, drawn in terminal cells: meters, gauges, bars, columns, lines, sparklines, heatmaps and timelines. Each chart is an ordinary SwiftTUI `View` that takes plain Swift values.

This is not a port of Apple's [Swift Charts](https://developer.apple.com/documentation/charts). Terminal cells are too coarse for its grammar of composable marks, so this library has a typed view for each kind of chart.

<img src="Media/column-chart.gif" width="504" alt="A column chart of energy by hour moving between three sets of data">

The library uses SwiftTUI Core. The runnable gallery and its launcher integration tests
live in the separate `Gallery` package. Run `swift test --package-path Gallery --no-parallel` to test it.

## Usage

Pin both packages exactly while the 1.0.0 alpha API is changing.

[Usage guide](https://swifttui.sh/docs/charts/documentation/swifttuicharts/getting-started) · [API reference](https://swifttui.sh/docs/charts/documentation/swifttuicharts)

Add the `SwiftTUICharts` product to your SwiftTUI target.

```swift
dependencies: [
  .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.12"),
  .package(url: "https://github.com/SwiftTUI/swift-tui-charts.git", exact: "1.0.0-alpha.12"),
],
targets: [
  .executableTarget(
    name: "MyApp",
    dependencies: [
      .product(name: "SwiftTUI", package: "swift-tui"),
      .product(name: "SwiftTUICharts", package: "swift-tui-charts"),
    ]
  )
]
```

Give a chart its values and place it like any other view. Change the values inside `withAnimation`, or put `.animation(_:value:)` on the chart, and its marks move to the new data while labels and scales change at once. [Animating chart data](https://swifttui.sh/docs/charts/documentation/swifttuicharts/animating-chart-data) has the rules, including what a chart does when the number of marks changes.

```swift
import SwiftTUI
import SwiftTUICharts

struct Dashboard: View {
  @State private var busy = false

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Meter("Load", value: busy ? 0.84 : 0.31, tone: busy ? .warning : .success)
      ColumnChart("Requests per hour", entries: [
        .init("09", value: busy ? 72 : 24),
        .init("10", value: busy ? 66 : 36),
        .init("11", value: busy ? 84 : 32),
      ])
      Button(busy ? "Quiet hour" : "Busy hour") {
        withAnimation(.easeInOut) { busy.toggle() }
      }
    }
  }
}
```

Run `swift run --package-path Gallery -c release chart-gallery` from this package. Use ↑/↓ to browse and Space to move the chart to its next set of data.

## Changes in 1.0.0-alpha.8

Charts now use fractional bars, signed columns and multi-row sparklines.
Line charts can draw with braille or octants, heat maps have a true-color
ramp, and timelines can show parallel lanes. The
[dashboard guide](Sources/SwiftTUICharts/SwiftTUICharts.docc/Building-Dashboards.md)
shows how to choose these styles and their fallbacks.

## Charts

<table>
<thead><tr><th>Chart</th><th width="532">Preview</th></tr></thead>
<tbody>
<tr><td><code>Meter</code><br>One value as a share of its total, drawn as the filled part of a track.</td><td><img src="Media/meter.png" width="504" alt="Three meters for battery charge, solar output and wind output"></td></tr>
<tr><td><code>ThresholdGauge</code><br>A marker on a track divided into bands. The marker takes the tone of the band it is in.</td><td><img src="Media/threshold-gauge.png" width="504" alt="Three feeder loads as markers on tracks divided into bands"></td></tr>
<tr><td><code>BarChart</code><br>Labeled values as horizontal bars scaled to the largest, each bar in its own tone.</td><td><img src="Media/bar-chart.png" width="504" alt="Five horizontal bars of power output, one for each generating unit"></td></tr>
<tr><td><code>ColumnChart</code><br>Columns above or below a baseline, with short labels.</td><td><img src="Media/column-chart.png" width="504" alt="Twelve columns of energy by hour that rise toward midday"></td></tr>
<tr><td><code>ComparisonChart</code><br>Current values as bars with a marker at each baseline, to show what is ahead of or behind a forecast.</td><td><img src="Media/comparison-chart.png" width="504" alt="Bars for solar, wind and battery energy with markers at their forecasts"></td></tr>
<tr><td><code>BulletChart</code><br>One value as a bar on a scale, with a marker at its target.</td><td><img src="Media/bullet-chart.png" width="504" alt="Three bars for renewable share, yield and reserve, each with a target marker"></td></tr>
<tr><td><code>StackedBarChart</code><br>The parts of a whole as segments of one bar, measured against their sum or a total that you set.</td><td><img src="Media/stacked-bar-chart.png" width="504" alt="Two bars split into wind, battery and diesel segments above a legend"></td></tr>
<tr><td><code>Sparkline</code><br>A trend over one or more rows, scaled from the lowest sample to the highest.</td><td><img src="Media/sparkline.png" width="504" alt="Sparklines of wind speed, irradiance and grid frequency"></td></tr>
<tr><td><code>HeatStrip</code><br>A row of cells that shade with the value, for intensity across ordered categories.</td><td><img src="Media/heat-strip.png" width="504" alt="Two rows of shaded cells for demand and solar output in two-hour blocks"></td></tr>
<tr><td><code>CalendarHeatmap</code><br>A cell for each day, shaded by value and arranged in weeks under month labels.</td><td><img src="Media/calendar-heatmap.png" width="504" alt="A grid of shaded days from January to October, one row for each weekday"></td></tr>
<tr><td><code>LineChart</code> with <code>.line</code> series<br>One or more series as lines over shared axes of numbers or dates, with a legend.</td><td><img src="Media/line-chart.png" width="504" alt="Two lines for energy used and energy generated per day"></td></tr>
<tr><td><code>LineChart</code> with <code>.area</code> series<br>A series with the area between its line and a baseline filled.</td><td><img src="Media/area-chart.png" width="504" alt="Surplus power over a day as a line with the area to zero filled"></td></tr>
<tr><td><code>LineChart</code> with <code>.step</code> series<br>Levels that hold until the next point, drawn as steps.</td><td><img src="Media/step-chart.png" width="504" alt="Planned and actual battery dispatch as two stepped lines"></td></tr>
<tr><td><code>Timeline</code><br>Events on one or more lanes, with optional forks, merges and detail text.</td><td><img src="Media/timeline.png" width="504" alt="Four logged events on a vertical line, three with a line of detail"></td></tr>
<tr><td><code>Legend</code><br>A key that pairs each label with a marker in its tone.</td><td><img src="Media/legend.png" width="504" alt="Two legends: the sources of supply and the states of a feeder"></td></tr>
</tbody>
</table>

Each chart carries an accessibility summary and its source values as [navigable data](docs/ACCESSIBILITY.md). Use `ChartDataView` to show exact values or to offer an accessible alternative to a custom graphic. Charts render in terminals and browsers. In a terminal they adapt to its capabilities, from true color down to ASCII without color.

## Compatibility and license

The [compatibility policy](docs/COMPATIBILITY.md) describes the supported version lines. SwiftTUI Charts is available under the [MIT license](LICENSE).
