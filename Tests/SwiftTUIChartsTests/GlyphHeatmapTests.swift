import SwiftTUICharts
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@MainActor
@Suite struct GlyphHeatmapTests {
  private func strip(
    mode: ChartHeatmapStyle = .cells, level: HostColorLevel = .trueColor,
    differentiate: Bool = false, tier: GlyphTier = .standard
  ) -> RenderResult {
    var environment = EnvironmentValues()
    environment.colorLevel = level
    environment.glyphTier = tier
    environment.accessibilityPreferences.differentiateWithoutColor = differentiate
    let chart = HeatStrip(
      entries: (1...7).map { .init(String($0), value: Double($0)) }, cellWidth: 1,
      label: { EmptyView() }, summary: { EmptyView() })
    return ContractTestRenderer().render(
      chart.chartHeatmapStyle(mode),
      context: .init(environmentValues: environment))
  }

  @Test("true-color samples keep a continuous ramp and pair in source order")
  func pairedRamp() throws {
    let single = strip()
    let row = try #require(single.rasterSurface.cells.first)
    let colors = row.compactMap { $0.style?.backgroundColor }
    #expect(colors.count == 7 && distinctCount(colors) == 7)
    let packed = strip(mode: .halfBlocks)
    let samples = packed.rasterSurface.cells[0].filter { $0.character == "▀" }
    try #require(samples.count == 4 && colors.count == 7)
    for i in 0..<7 {
      let style = samples[i / 2].style
      #expect((i.isMultiple(of: 2) ? style?.foregroundColor : style?.backgroundColor) == colors[i])
    }
    #expect(packed.rasterSurface.lines[1] == "1 3 5 7")
    #expect(packed.rasterSurface.lines[2].hasPrefix("2 4 6"))
    #expect(
      renderLinearAccessibilityOutput(single.semanticSnapshot)
        == renderLinearAccessibilityOutput(packed.semanticSnapshot))
  }

  @Test("indexed or color-independent rendering retains individual shade marks")
  func shadeFallback() {
    for frame in [
      strip(mode: .halfBlocks, level: .ansi16),
      strip(mode: .halfBlocks, level: .ansi256), strip(mode: .halfBlocks, differentiate: true),
    ] {
      #expect(frame.rasterSurface.lines[0] == "░ ▒ ▒ ▓ ▓ █ █")
    }
    #expect(
      strip(mode: .halfBlocks, tier: .ascii).rasterSurface.lines.joined().allSatisfy { $0.isASCII })
  }

  @Test("calendar half cells respect week edges and shared accessibility records")
  func calendarPairs() {
    let calendar = CalendarHeatmap(
      days: (1...6).map { .init(chartAnimationDate(day: $0), value: Double($0)) },
      weekStart: .monday, calendar: chartAnimationCalendar, showsMonthHeader: false,
      showsDayLabels: false, showsScaleLegend: false, label: { EmptyView() },
      summary: { EmptyView() })
    let renderer = ContractTestRenderer()
    let full = renderer.render(calendar)
    let paired = renderer.render(calendar.chartHeatmapStyle(.halfBlocks))
    #expect(full.rasterSurface.lines.count == 7)
    #expect(paired.rasterSurface.lines == ["▄", "▀", "▀", "▀"])
    #expect(
      renderLinearAccessibilityOutput(full.semanticSnapshot)
        == renderLinearAccessibilityOutput(paired.semanticSnapshot))
  }
}
