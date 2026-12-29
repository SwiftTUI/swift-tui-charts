import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import SwiftTUICharts

@MainActor
@Suite struct GlyphTimelineTests {
  private let pipeline: [TimelineEntry] = [
    .init("Start", forks: [42]),
    .init("Compile"),
    .init("Lint", lane: 42),
    .init("Join", merges: [42]),
    .init("Ship"),
  ]

  @Test("a fork and merge have independent connections, colors and accessible records")
  func rails() throws {
    let chart = Timeline(pipeline, laneColors: [0: .red, 42: .blue])
    let frame = ContractTestRenderer().render(chart)
    #expect(
      frame.rasterSurface.lines.map { String($0.prefix(3)) } == [
        "●  ", "├─┐", "● │", "│ ●", "● │", "├─┘", "●  ",
      ])
    let rows = frame.rasterSurface.cells
    try #require(rows.count == 7 && rows.allSatisfy { $0.count >= 3 })
    #expect(rows[1][0].style?.foregroundColor == .red)
    #expect(rows[1][2].style?.foregroundColor == .blue)
    #expect(rows[5][2].style?.foregroundColor == .blue)
    let spoken = renderLinearAccessibilityOutput(frame.semanticSnapshot)
    #expect(spoken.contains("Fork to lane 42"))
    #expect(pipeline[3].record(multiple: true).detail == "Lane 0, Merge from lane 42")
    let ascii = ContractTestRenderer().render(chart, context: .init(glyphTier: .ascii))
    #expect(ascii.rasterSurface.lines[1].hasPrefix("+-+"))
    #expect(ascii.rasterSurface.lines.joined().allSatisfy { $0.isASCII })
  }

  @Test("sparse IDs, reopened lanes and detail rows preserve rail continuity")
  func sparse() {
    let entries: [TimelineEntry] = [
      .init("a", detail: "first", forks: [.max]),
      .init("b", lane: .max),
      .init("join", merges: [.max]),
      .init("gap"),
      .init("fork", forks: [.max]),
      .init("c", lane: .max),
    ]
    let rail = TimelineRail(
      entries: entries, lanes: [0, .max], colors: [.red, .blue],
      tier: .standard, cues: false)
    #expect(rail.width == 3 && rail.height == 10)
    #expect(rail.lines.cell(at: .init(x: 0, y: 1))?.glyph == "│")
    #expect(rail.lines.cell(at: .init(x: 2, y: 5))?.glyph == "┘")
    #expect(rail.lines.cell(at: .init(x: 2, y: 6)) == nil)
    #expect(rail.lines.cell(at: .init(x: 2, y: 8))?.glyph == "┐")
  }

  @Test("one lane keeps compact details and connectors")
  func singleLane() {
    let entries: [TimelineEntry] = [.init("first", detail: "progress"), .init("last")]
    let lines = ContractTestRenderer().render(Timeline(entries)).rasterSurface.lines
    #expect(lines.map { String($0.prefix(1)) } == ["├", "│", "╰"])
    let shifted = entries.map { entry in
      var copy = entry
      copy.lane = 24
      return copy
    }
    #expect(ContractTestRenderer().render(Timeline(shifted)).rasterSurface.lines == lines)
  }
}
