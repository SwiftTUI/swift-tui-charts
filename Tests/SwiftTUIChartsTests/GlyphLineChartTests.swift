import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import SwiftTUICharts

@MainActor
@Suite struct GlyphLineChartTests {
  private func plot(
    _ style: LineChartMarkStyle, tier: GlyphTier,
    kind: LineChartSeriesStyle = .line, gap: Bool = false
  ) -> RenderResult {
    var points: [LineChartPoint] = [.init(x: 0, y: 0), .init(x: 1, y: 1)]
    if gap { points.insert(.init(x: 0.5, y: .nan), at: 1) }
    let chart = LineChart(
      series: [.init("load", points: points, style: kind)],
      height: 4, width: 20, label: { EmptyView() }, summary: { EmptyView() }
    )
    .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden).chartLineMarkStyle(style)
    return ContractTestRenderer().render(chart, context: .init(glyphTier: tier))
  }

  @Test("the same chart has a portable, braille or octant plot without changing its data")
  func styles() {
    let ascii = plot(.elbows, tier: .ascii)
    for style in [LineChartMarkStyle.braille, .octant] {
      #expect(plot(style, tier: .ascii).rasterSurface.lines == ascii.rasterSurface.lines)
      #expect(
        plot(style, tier: .basic).rasterSurface.lines
          == plot(.elbows, tier: .basic).rasterSurface.lines)
    }
    #expect(ascii.rasterSurface.lines.joined().allSatisfy { $0.isASCII })
    let dots = plot(.braille, tier: .standard)
    let blocks = plot(.octant, tier: .legacy)
    #expect(plot(.octant, tier: .standard).rasterSurface.lines == dots.rasterSurface.lines)
    #expect(
      dots.rasterSurface.lines.joined().unicodeScalars.contains {
        (0x2801...0x28ff).contains($0.value)
      })
    #expect(
      blocks.rasterSurface.lines.joined().unicodeScalars.contains {
        (0x1CD00...0x1CDE5).contains($0.value)
      })
    #expect(dots.rasterSurface.size == ascii.rasterSurface.size)
    #expect(
      renderLinearAccessibilityOutput(dots.semanticSnapshot)
        == renderLinearAccessibilityOutput(blocks.semanticSnapshot))
  }

  @Test("each column packs two samples, and gaps split the line")
  func sampling() {
    for style in [LineChartMarkStyle.braille, .octant] {
      let lines = plot(style, tier: .legacy, gap: true).rasterSurface.lines.prefix(4)
      #expect(lines.joined().count { !$0.isWhitespace } == 2)
      #expect(lines.first?.last != " " && lines.last?.first != " ")
    }
    let line = plot(.braille, tier: .standard).rasterSurface.lines.prefix(4)
    let setBits = line.joined().unicodeScalars.reduce(0) { count, scalar in
      count
        + ((0x2800...0x28ff).contains(scalar.value) ? (scalar.value - 0x2800).nonzeroBitCount : 0)
    }
    #expect(setBits == 40)
    let step = plot(.braille, tier: .standard, kind: .step).rasterSurface.lines
    let area = plot(.braille, tier: .standard, kind: .area).rasterSurface.lines
    #expect(step != area && area.joined().contains("⣿"))
  }
}
