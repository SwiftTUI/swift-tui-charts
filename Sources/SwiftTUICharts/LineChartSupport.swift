import SwiftTUIViews

/// Draws the plot, the axes and the legend of `series`.
///
/// `sampledSeries` replaces the plotted points while an animation runs. It holds the same
/// series with their points in plot units, and the plot draws them in `lineChartUnitDomain`.
/// The axes, the baseline, the tones and the legend always come from `series`.
@MainActor
@ViewBuilder
func lineChartBody(
  series: [LineChartSeries],
  height: Int,
  width: Int,
  xAxis: LineChartXAxis,
  yAxis: LineChartYAxis,
  legend: LineChartLegendConfig,
  baseline: LineChartBaseline,
  sharedDomain: LineChartDomain? = nil,
  sampledSeries: [LineChartSeries]? = nil
) -> some View {
  let yAxisLabelWidth = yAxis.isHidden ? 0 : 6
  let yAxisChromeWidth = yAxis.isHidden ? 0 : 1
  let plotWidth = max(1, width - yAxisLabelWidth - yAxisChromeWidth)
  let plotHeight = max(1, height)

  let domainOrNil = sharedDomain ?? plotDomain(series: series)
  let domain = domainOrNil ?? LineChartDomain(x: 0...1, y: 0...1)

  let yTicks = yAxisTickLabels(
    domain: domain.y,
    ticks: yAxis.ticks,
    format: yAxis.format,
    plotHeight: plotHeight
  )
  let xTicks = xAxisTickLabels(
    domain: domain.x,
    ticks: xAxis.ticks,
    format: xAxis.format,
    plotWidth: plotWidth
  )

  let baselineRow: Int = {
    switch baseline {
    case .zero:
      return yCell(value: 0, domain: domain.y, plotHeight: plotHeight)
    case .auto:
      return plotHeight - 1
    }
  }()

  let composed = composeSeriesGrids(
    series: sampledSeries ?? series,
    domain: sampledSeries == nil ? domain : lineChartUnitDomain,
    plotWidth: plotWidth,
    plotHeight: plotHeight,
    baselineRow: baselineRow
  )
  let composedGrid = composed.grid
  let cellSeriesIndex = composed.seriesIndex
  let tones = series.map {
    $0.tone == .automatic ? AnyShapeStyle(.tint) : metricAccentStyle(for: $0.tone)
  }

  VStack(alignment: .leading, spacing: 0) {
    if legend.position == .top {
      legendStrip(series: series, spacing: legend.itemSpacing)
    }
    ForEach(0..<plotHeight, id: \.self) { row in
      HStack(alignment: .center, spacing: 0) {
        if !yAxis.isHidden {
          let yLabel = yTicks.first(where: { $0.row == row })?.text ?? ""
          Text(yLabel)
            .frame(width: yAxisLabelWidth, alignment: .trailing)
            .foregroundStyle(.separator)
          Text(row == baselineRow ? "┼" : "┤")
            .foregroundStyle(.separator)
        }
        lineChartRow(composedGrid[row], seriesIndices: cellSeriesIndex[row], tones: tones)
      }
    }
    HStack(alignment: .center, spacing: 0) {
      Text(String(repeating: " ", count: yAxisLabelWidth))
      if !yAxis.isHidden {
        Text("┼")
          .foregroundStyle(.separator)
      }
      Text(String(repeating: "─", count: plotWidth))
        .foregroundStyle(.separator)
    }
    if !xAxis.isHidden {
      HStack(alignment: .center, spacing: 0) {
        Text(String(repeating: " ", count: yAxisLabelWidth + yAxisChromeWidth))
        Text(formatXAxisLine(xTicks: xTicks, plotWidth: plotWidth))
          .foregroundStyle(.separator)
      }
    }
    if legend.position == .bottom {
      legendStrip(series: series, spacing: legend.itemSpacing)
    }
  }
}

// One public rich Text value per plot row keeps glyph/style runs in the text
// payload instead of resolving a view and identity for every chart cell.
@MainActor
private func lineChartRow(
  _ cells: [LineRasterCell?], seriesIndices: [Int?], tones: [AnyShapeStyle]
) -> Text {
  var interpolation = Text.StringInterpolation(
    literalCapacity: cells.count, interpolationCount: cells.count)
  var run = ""
  var previousStyle: AnyShapeStyle?
  for column in cells.indices {
    let style =
      seriesIndices[column].flatMap { tones.indices.contains($0) ? tones[$0] : nil }
      ?? AnyShapeStyle(.separator)
    if let previousStyle, previousStyle != style {
      interpolation.appendInterpolation(Text(run).foregroundStyle(previousStyle))
      run = ""
    }
    run.append(cells[column]?.glyph ?? " ")
    previousStyle = style
  }
  if let previousStyle {
    interpolation.appendInterpolation(Text(run).foregroundStyle(previousStyle))
  }
  return Text(Text.RichContent(stringInterpolation: interpolation))
}

/// Center each label on its tick, shifting it inward at either edge. Reserve the two
/// endpoints first (the left wins if they collide), then fit interior labels from the
/// left. Adjacent labels require a blank cell. Skip labels wider than the plot.
func formatXAxisLine(xTicks: [AxisTickLabel], plotWidth: Int) -> String {
  func columns(for tick: AxisTickLabel) -> Range<Int>? {
    let width = layoutText(for: tick.text, width: nil).size.width
    guard width > 0, width <= plotWidth else { return nil }
    let start = min(max(0, tick.col - width / 2), plotWidth - width)
    return start..<(start + width)
  }

  var line = ""
  var end = 0
  func append(_ text: String, in columns: Range<Int>) {
    line += String(repeating: " ", count: columns.lowerBound - end) + text
    end = columns.upperBound
  }

  if let first = xTicks.first, let span = columns(for: first) {
    append(first.text, in: span)
  }
  let last = xTicks.dropFirst().last
  let lastSpan = last.flatMap(columns).flatMap { end == 0 || $0.lowerBound > end ? $0 : nil }
  for tick in xTicks.dropFirst().dropLast() {
    guard let span = columns(for: tick), end == 0 || span.lowerBound > end,
      lastSpan.map({ span.upperBound < $0.lowerBound }) ?? true
    else { continue }
    append(tick.text, in: span)
  }
  if let last, let lastSpan { append(last.text, in: lastSpan) }
  return line + String(repeating: " ", count: plotWidth - end)
}

@MainActor
@ViewBuilder
private func legendStrip(series: [LineChartSeries], spacing: Int) -> some View {
  HStack(alignment: .center, spacing: spacing) {
    ForEach(series.indices, id: \.self) { index in
      let toneStyle =
        series[index].tone == .automatic
        ? AnyShapeStyle(.tint)
        : metricAccentStyle(for: series[index].tone)
      HStack(alignment: .center, spacing: 1) {
        Text("●").foregroundStyle(toneStyle)
        Text(series[index].label).foregroundStyle(.foreground)
        ChartToneCue(tone: series[index].tone)
      }
    }
  }
}
