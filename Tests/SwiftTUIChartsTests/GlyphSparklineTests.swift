import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import SwiftTUICharts

@MainActor
@Suite struct GlyphSparklineTests {
  @Test("every row adds eight Unicode levels or five ASCII levels")
  func levels() {
    for tier in GlyphTier.allCases {
      let ladder = tier == .ascii ? "_.-=#" : "▁▂▃▄▅▆▇█"
      for height in [1, 3, 6] {
        let count = height * ladder.count
        let values = (0..<count).map(Double.init)
        let rows = sparklineRows(marks: sparklineMarks(values), height: height, tier: tier)
        #expect(rows.count == height)
        for row in rows.indices {
          let expected =
            String(repeating: " ", count: (height - 1 - row) * ladder.count)
            + ladder + String(repeating: String(ladder.last!), count: row * ladder.count)
          #expect(rows[row] == expected)
        }
      }
    }
  }

  @Test("five ASCII marks exist in the raw raster, independent of the writer")
  func asciiRaster() {
    let view = Sparkline(
      values: [0, 1, 2, 3, 4], label: { EmptyView() }, summary: { EmptyView() })
    let frame = ContractTestRenderer().render(view, context: .init(glyphTier: .ascii))
    #expect(frame.rasterSurface.lines == ["_.-=#"])
  }

  @Test("gaps remain empty, rules mark even a full column, and height one keeps the old series")
  func rules() {
    let marks = sparklineMarks([0, .nan, 1])
    #expect(sparklineRows(marks: marks, height: 1, tier: .standard) == ["▁ █"])
    #expect(
      sparklineRows(marks: marks, height: 2, tier: .standard, ruleColumns: [0, 2])
        == ["| |", "▁ █"])
    #expect(sparklineRows(marks: marks, height: 0, tier: .ascii) == ["_ #"])
  }
}
