import Foundation
import SwiftTUICharts
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

// Public render-behavior assertions for every chart family: each test drives
// the public one-shot renderer and asserts on the composed raster surface,
// pinning the user-visible glyph contract (labels, summaries, track glyphs,
// markers) without reaching into framework internals.
@MainActor
@Suite
struct ChartSurfaceRenderTests {
  @Test(
    "LineChart uses its full width with visible and hidden y-axis labels",
    arguments: [20, 40, 52], [true, false])
  func lineChartWidth(width: Int, showLabels: Bool) {
    let series = LineChartSeries("S", points: [.init(x: 0, y: 0), .init(x: 1, y: 10_000)])
    let chart = LineChart("W", series: [series], height: 5, width: width)
      .chartYAxis(showLabels ? .automatic : .hidden)
    let surface = ContractTestRenderer().render(
      chart, context: .init(identity: testIdentity("Width"))
    )
    .rasterSurface
    let rule = String(repeating: "─", count: showLabels ? width - 7 : width)
    #expect(surface.lines.contains((showLabels ? "      ┼" : "") + rule))
    #expect(surface.size.width == width)
  }

  @Test("Meter and Sparkline render compact metrics displays")
  func metricsDisplaysRenderCompactTracksAndTrendGlyphs() {
    let meterArtifacts = ContractTestRenderer().render(
      Meter("Health", value: 7, total: 10, tone: .success, barWidth: 8),
      context: .init(identity: testIdentity("MeterDisplay"))
    )
    let sparklineArtifacts = ContractTestRenderer().render(
      Sparkline("Trend", values: [1, 3, 2, 5, 8], tone: .warning),
      context: .init(identity: testIdentity("SparklineDisplay"))
    )

    let meterSurface = meterArtifacts.rasterSurface.lines.joined(separator: "\n")
    let sparklineSurface = sparklineArtifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(meterSurface.contains("Health"))
    #expect(meterSurface.contains("70%"))
    #expect(meterSurface.contains("█"))
    #expect(sparklineSurface.contains("Trend"))
    #expect(sparklineSurface.contains("lo 1 hi 8"))
    #expect(sparklineSurface.contains("▁"))
  }

  @Test("Timeline renders a compact sequence of entries")
  func timelineRendersEntryList() {
    let timelineArtifacts = ContractTestRenderer().render(
      Timeline([
        .init("Queued", detail: "Awaiting input", tone: .warning),
        .init("Applied", detail: "Value committed", tone: .success),
      ]),
      context: .init(identity: testIdentity("TimelineDisplay"))
    )

    let timelineSurface = timelineArtifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(timelineSurface.contains("Queued"))
    #expect(timelineSurface.contains("Applied"))
    #expect(timelineSurface.contains("├"))
    #expect(timelineSurface.contains("╰"))
  }

  @Test("Timeline entries without detail collapse to a single row")
  func compactTimelineEntriesDoNotRenderContinuationRows() {
    let artifacts = ContractTestRenderer().render(
      Timeline([
        .init("Value 0 | preset 0", tone: .info),
        .init("Mode inspect | tab flow", tone: .warning),
      ]),
      context: .init(identity: testIdentity("CompactTimeline"))
    )

    #expect(artifacts.rasterSurface.lines.count == 2)
    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("Value 0 | preset 0"))
    #expect(surface.contains("Mode inspect | tab flow"))
    #expect(!surface.contains("│"))
  }

  @Test("BarChart renders labeled bars, summaries, and value text")
  func barChartRendersCompactDashboardBars() {
    let artifacts = ContractTestRenderer().render(
      BarChart(
        "Run Stats",
        entries: [
          .init("value", value: 4, tone: .success),
          .init("preset", value: 7, tone: .info),
          .init("delta", value: 2, tone: .warning),
        ],
        barWidth: 8,
        labelWidth: 6
      ),
      context: .init(identity: testIdentity("BarChart"))
    )

    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("Run Stats"))
    #expect(surface.contains("max 7"))
    #expect(surface.contains("value"))
    #expect(surface.contains("preset"))
    #expect(surface.contains("delta"))
    #expect(surface.contains("█"))
  }

  @Test("BulletChart renders a filled track with a distinct target marker")
  func bulletChartRendersCurrentVsTargetTrack() {
    let artifacts = ContractTestRenderer().render(
      BulletChart(
        "Range",
        value: 4,
        target: 6,
        total: 8,
        tone: .success,
        barWidth: 8
      ),
      context: .init(identity: testIdentity("BulletChart"))
    )

    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("Range"))
    #expect(surface.contains("t 6"))
    #expect(surface.contains("█"))
    #expect(surface.contains("◇") || surface.contains("◆"))
  }

  @Test("ComparisonChart renders current tracks against baseline markers")
  func comparisonChartRendersCompactComparisonRows() {
    let artifacts = ContractTestRenderer().render(
      ComparisonChart(
        "Run Compare",
        entries: [
          .init("value", current: 4, baseline: 6, total: 8, tone: .warning),
          .init("delta", current: 2, baseline: 0, total: 8, tone: .success),
        ],
        barWidth: 8,
        labelWidth: 6
      ),
      context: .init(identity: testIdentity("ComparisonChart"))
    )

    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("Run Compare"))
    #expect(surface.contains("max 8"))
    #expect(surface.contains("value"))
    #expect(surface.contains("4/6"))
    #expect(surface.contains("◆") || surface.contains("◇"))
  }

  @Test("ThresholdGauge renders banded tracks with a positioned marker")
  func thresholdGaugeRendersCompactBands() {
    let artifacts = ContractTestRenderer().render(
      ThresholdGauge(
        "Preset Sync",
        value: 6,
        total: 10,
        bands: [
          .init(upTo: 3, tone: .warning),
          .init(upTo: 7, tone: .info),
          .init(upTo: 10, tone: .success),
        ],
        barWidth: 8
      ),
      context: .init(identity: testIdentity("ThresholdGauge"))
    )

    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("Preset Sync"))
    #expect(surface.contains("6/10"))
    #expect(surface.contains("◆"))
    #expect(surface.contains("━"))
  }

  @Test("ColumnChart renders stacked rows plus a compact label strip")
  func columnChartRendersCompactVerticalBars() {
    let artifacts = ContractTestRenderer().render(
      ColumnChart(
        "Preset Flow",
        entries: [
          .init("-3", value: 3, tone: .warning),
          .init("0", value: 0, tone: .info),
          .init("7", value: 7, tone: .success),
        ],
        chartHeight: 4,
        columnWidth: 2
      ),
      context: .init(identity: testIdentity("ColumnChart"))
    )

    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("Preset Flow"))
    #expect(surface.contains("max 7"))
    #expect(surface.contains("-3"))
    #expect(surface.contains("7"))
    #expect(surface.contains("██"))
  }

  @Test("Legend renders tone-aware markers with compact labels")
  func legendRendersCompactToneKeys() {
    let artifacts = ContractTestRenderer().render(
      Legend(
        items: [
          .init("live", tone: .success),
          .init("preset", tone: .info),
          .init("delta", tone: .warning),
        ],
        itemSpacing: 1
      ),
      context: .init(identity: testIdentity("Legend"))
    )

    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("■"))
    #expect(surface.contains("live"))
    #expect(surface.contains("preset"))
    #expect(surface.contains("delta"))
  }

  @Test("StackedBarChart renders a proportional multi-tone track")
  func stackedBarChartRendersCompactSegments() {
    let artifacts = ContractTestRenderer().render(
      StackedBarChart(
        "Run Stats",
        entries: [
          .init("live", value: 4, tone: .success),
          .init("preset", value: 2, tone: .info),
          .init("delta", value: 1, tone: .warning),
        ],
        barWidth: 8
      ),
      context: .init(identity: testIdentity("StackedBarChart"))
    )

    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("Run Stats"))
    #expect(surface.contains("sum 7"))
    #expect(surface.contains("█"))
  }

  @Test("HeatStrip renders intensity cells plus a compact label row")
  func heatStripRendersCompactIntensityRow() {
    let artifacts = ContractTestRenderer().render(
      HeatStrip(
        "Preset Flow",
        entries: [
          .init("-3", value: 3, tone: .warning),
          .init("0", value: 0, tone: .info),
          .init("7", value: 7, tone: .success),
        ],
        cellWidth: 2
      ),
      context: .init(identity: testIdentity("HeatStrip"))
    )

    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("Preset Flow"))
    #expect(surface.contains("hi 7"))
    #expect(surface.contains("-3"))
    #expect(surface.contains("7"))
    #expect(artifacts.rasterSurface.cells[1].filter { $0.style?.backgroundColor != nil }.count == 6)
  }

  // STUI-1177: an area shades from its line to the chart baseline on both sides.
  // The 20×5 plot maps X 0...19 to columns and Y 1...-1 to rows 0...4, so zero is
  // row 2 and the automatic baseline is the bottom row.
  @Test(
    "LineChart area shades toward its baseline from either side (w2c15, w2c16)",
    arguments: [LineChartBaseline.zero, .auto])
  func lineChartAreaShadesTowardBaseline(baseline: LineChartBaseline) throws {
    let points: [LineChartPoint] = [
      .init(x: 0, y: 1), .init(x: 9, y: 1), .init(x: 10, y: .nan),
      .init(x: 11, y: -1), .init(x: 19, y: -1),
    ]
    let artifacts = ContractTestRenderer().render(
      LineChart("Net", series: [.init("net", points: points, style: .area)], height: 5, width: 20)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartBaseline(baseline),
      context: .init(identity: testIdentity("AreaBaseline")),
      proposal: .init(width: 20, height: 8)
    )
    let lines = artifacts.rasterSurface.lines
    try #require(lines.count >= 6)
    // The header occupies the first row; the five plot rows follow it.
    let plot = lines[1...5].map { line in
      let cells = String(line.prefix(20))
      return cells + String(repeating: " ", count: 20 - cells.count)
    }
    let expected: [String]
    switch baseline {
    case .zero:
      expected = [
        "──────────          ",
        "▒▒▒▒▒▒▒▒▒▒          ",
        "▒▒▒▒▒▒▒▒▒▒ ▒▒▒▒▒▒▒▒▒",
        "           ▒▒▒▒▒▒▒▒▒",
        "           ─────────",
      ]
    case .auto:
      expected = [
        "──────────          ",
        "▒▒▒▒▒▒▒▒▒▒          ",
        "▒▒▒▒▒▒▒▒▒▒          ",
        "▒▒▒▒▒▒▒▒▒▒          ",
        "▒▒▒▒▒▒▒▒▒▒ ─────────",
      ]
    }
    #expect(plot == expected)
  }

  // STUI-1175: a one-row plot has a single Y tick cell. The row shows its first
  // tick, the upper bound, both before and after the one-tick-per-cell cap.
  @Test("one-row LineChart labels its plot row with the upper bound (w3c17)")
  func oneRowLineChartLabelsUpperBound() {
    let points: [LineChartPoint] = [.init(x: 0, y: 0), .init(x: 10, y: 10)]
    let artifacts = ContractTestRenderer().render(
      LineChart("Trend", series: [.init("trend", points: points)], height: 1, width: 20)
        .chartYAxis(.values(count: 5, format: .number.locale(Locale(identifier: "en_US_POSIX"))))
        .chartXAxis(.hidden)
        .chartLegend(.hidden),
      context: .init(identity: testIdentity("OneRowLineChart")),
      proposal: .init(width: 20, height: 6)
    )
    let lines = artifacts.rasterSurface.lines
    #expect(lines.filter { $0.hasPrefix("    10┼") }.count == 1)
    #expect(!lines.contains { $0.hasPrefix("     0┼") })
  }
}
