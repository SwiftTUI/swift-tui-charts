import SwiftTUIViews

/// The glyph family used for marks in a line chart.
public enum LineChartMarkStyle: Hashable, Sendable {
  /// The default. One box-drawing elbow per cell, or ASCII connectors.
  case elbows
  /// Two columns by four rows of dots in each cell.
  case braille
  /// Two columns by four rows of solid samples where the host supports octants.
  case octant

  func grid(for tier: GlyphTier) -> CanvasGrid? {
    guard tier >= .standard, self != .elbows else { return nil }
    return self == .octant && tier >= .legacy ? .octant2x4 : .braille2x4
  }
}

/// Rasterize in the canvas's sample space. Authored order, gaps, the shared
/// domain and keyed animation samples follow the same rules as elbow plots.
struct LineChartCanvas: CanvasDrawing {
  let series: [LineChartSeries]
  let domain: LineChartDomain
  let colors: [Color]
  let baseline: Double

  func draw(into context: inout CanvasContext) {
    let size = context.gridSize
    guard size.width > 0, size.height > 0 else { return }
    let axis = chartCellOffset(baseline, maximum: size.height - 1)
    for (line, ink) in zip(series, colors) {
      var previous: GridSample?
      for point in line.points {
        guard point.x.isFinite && point.y.isFinite else {
          previous = nil
          continue
        }
        let next = GridSample(
          x: xCell(value: point.x, domain: domain.x, plotWidth: size.width),
          y: yCell(value: point.y, domain: domain.y, plotHeight: size.height))
        var start = previous ?? next
        if line.style == .step {
          let elbow = GridSample(x: next.x, y: start.y)
          draw(from: start, to: elbow, color: ink, axis: nil, into: &context)
          start = elbow
        }
        draw(
          from: start, to: next, color: ink, axis: line.style == .area ? axis : nil, into: &context)
        previous = next
      }
    }
  }

  private func draw(
    from start: GridSample, to end: GridSample, color: Color, axis: Int?,
    into context: inout CanvasContext
  ) {
    let dx = end.x - start.x
    let dy = end.y - start.y
    let count = max(abs(dx), abs(dy))
    // Styled pixel writes keep distinct inks for different series. A terminal
    // can show one foreground ink in a cell, so the last series there wins.
    for i in 0...count {
      let t = Double(i) / Double(max(count, 1))
      let x = start.x + Int((Double(dx) * t).rounded())
      let y = start.y + Int((Double(dy) * t).rounded())
      let bottom = axis ?? y
      for row in min(y, bottom)...max(y, bottom) {
        context.setPixel(
          at: Point(x: (Double(x) + 0.5) / 2, y: (Double(row) + 0.5) / 4),
          foreground: color)
      }
    }
  }
}

func chartLineGlyph(_ glyph: Character, tier: GlyphTier) -> Character {
  guard tier == .ascii else { return glyph }
  switch glyph {
  case " ": return " "
  case "─": return "-"
  case "│": return "|"
  case "▒": return ":"
  case "•": return "*"
  default: return "+"
  }
}
