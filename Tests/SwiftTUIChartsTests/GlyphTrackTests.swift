import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import SwiftTUICharts

@MainActor
@Suite struct GlyphTrackTests {
  @Test("twelve cells carry 97 counts while the ASCII bar stays whole")
  func precision() {
    for tier in GlyphTier.allCases {
      let tracks = (0...96).map { step in
        let track = metricTrackString(fraction: Double(step) / 96, barWidth: 12, tier: tier)
        return track.filled + track.empty
      }
      #expect(Set(tracks).count == (tier == .ascii ? 13 : 97))
      #expect(tracks.allSatisfy { $0.count == 12 })
    }
  }

  @Test("two stacked segments share a cell, including its background")
  func stack() throws {
    let entries: [BarChartEntry] = [
      .init("a", value: 3, tone: .success), .init("b", value: 5, tone: .warning),
    ]
    let cells = stackedTrackCells(entries: entries, total: 8, barWidth: 4, tier: .standard)
    #expect(String(cells.map(\.glyph)) == "█▌██")
    #expect(cells[1].foreground == 0 && cells[1].background == 1)
    let view = StackedBarChart(entries: entries, barWidth: 4)
    let frame = ContractTestRenderer().render(view).rasterSurface
    let row = try #require(frame.cells.first { row in row.contains { $0.character == "▌" } })
    #expect(row[1].style?.foregroundColor == row[0].style?.foregroundColor)
    let background = try #require(row[1].style?.backgroundColor)
    #expect(background == row[2].style?.foregroundColor)
  }

  @Test("a target in the same cell is still unreached until the actual value catches it")
  func target() {
    for tier in GlyphTier.allCases {
      for current in [58.0, 61, 62] {
        let marker = tier < .standard ? (current < 61 ? "o" : "*") : (current < 61 ? "◇" : "◆")
        let comparison = ComparisonChart(
          entries: [.init("use1", current: current, baseline: 61, total: 100)], barWidth: 10)
        let bullet = BulletChart(value: current, target: 61, total: 100, barWidth: 10)
        let renderer = ContractTestRenderer()
        for lines in [
          renderer.render(comparison, context: .init(glyphTier: tier)).rasterSurface.lines,
          renderer.render(bullet, context: .init(glyphTier: tier)).rasterSurface.lines,
        ] {
          #expect(lines.joined().contains(marker))
        }
      }
    }
  }

  @Test("four rows offer 33 column heights, or five on ASCII")
  func columns() {
    let entries = (0...32).map { BarChartEntry("a", value: Double($0)) }
    let plot = ColumnPlot(entries: entries, height: 4, baseline: nil, mirrored: [])
    for tier in GlyphTier.allCases {
      let rendered = entries.indices.map { i in
        String(
          plot.fill(index: i, downward: false, sample: plot.fractions, tier: tier, opaque: false)
            .map(\.glyph))
      }
      #expect(Set(rendered).count == (tier == .ascii ? 5 : 33))
    }
  }

  @Test("negative tips require an opaque track and mirrored data has a sign")
  func negativeTips() {
    let entries: [BarChartEntry] = [.init("gain", value: 8), .init("loss", value: -5)]
    let plot = ColumnPlot(entries: entries, height: 4, baseline: 0, mirrored: [])
    #expect(plot.data.map(\.value) == [8, -5])
    let down = plot.fill(
      index: 1, downward: true, sample: plot.fractions, tier: .standard, opaque: true)
    #expect(down.count == 2 && down[1].glyph == "▆" && down[1].reverse)
    let clear = plot.fill(
      index: 1, downward: true, sample: plot.fractions, tier: .standard, opaque: false)
    #expect(clear.count == 1 && !clear[0].reverse)
    let pair = ColumnPlot(entries: [entries[0]], height: 5, baseline: nil, mirrored: [entries[1]])
    #expect(pair.data.map(\.value) == [8, -5])
    #expect(pair.fractions == [1, 0.625])
    let chart = ColumnChart(
      entries: entries, chartHeight: 4, columnWidth: 1, baseline: 0, trackBackground: .black)
    let lines = ContractTestRenderer().render(chart).rasterSurface.lines
    #expect(lines.contains("  ▆"))
  }

  @Test("distance from a nonzero baseline remains finite across opposite extremes")
  func extreme() {
    let edge = Double.greatestFiniteMagnitude
    let plot = ColumnPlot(
      entries: [.init("a", value: edge), .init("b", value: 0)],
      height: 4, baseline: -edge, mirrored: [])
    #expect(plot.fractions == [1, 0.5, 0, 0])
  }
}
