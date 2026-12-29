import SwiftTUIViews

/// Keep the event and its connector on separate rows so a bullet never obscures
/// a junction. A lane may reopen after a merge. Sparse IDs do not allocate gaps.
struct TimelineRail: CanvasDrawing {
  private struct Node: Sendable, Equatable {
    var point: CellPoint
    var color: Color
  }

  let width: Int
  let height: Int
  let lines: LineCanvas
  private let nodes: [Node]

  init(entries: [TimelineEntry], lanes: [Int], colors: [Color], tier: GlyphTier, cues: Bool) {
    let positions = Dictionary(uniqueKeysWithValues: lanes.enumerated().map { ($1, $0) })
    var lines = LineCanvas(tier: tier)
    var vertical = [(CellPoint, CellPoint, Color)]()
    var last = [Int: CellPoint]()
    var nodes = [Node]()
    var row = 0

    func touch(_ lane: Int, at row: Int) -> CellPoint {
      let index = positions[lane]!
      let point = CellPoint(x: index * 2, y: row)
      if let previous = last.updateValue(point, forKey: lane) {
        vertical.append((previous, point, colors[index]))
      }
      return point
    }

    for entry in entries {
      let point = touch(entry.lane, at: row)
      let ink = colors[positions[entry.lane]!]
      nodes.append(Node(point: point, color: ink))
      row += 1
      if cues && chartDataTone(entry.tone) != nil { row += 1 }
      if entry.detail != nil { row += 1 }
      guard entry.hasConnections else { continue }
      let anchor = touch(entry.lane, at: row)
      for lane in entry.merges where lane != entry.lane {
        let end = touch(lane, at: row)
        lines.line(from: end, to: anchor, color: colors[positions[lane]!])
        last[lane] = nil
      }
      for lane in entry.forks where lane != entry.lane {
        let start = touch(lane, at: row)
        lines.line(from: anchor, to: start, color: colors[positions[lane]!])
      }
      row += 1
    }
    // Draw vertical strokes last. A crossing retains the ink of the lane it crosses.
    for (start, end, color) in vertical {
      lines.line(from: start, to: end, color: color)
    }
    self.lines = lines
    self.nodes = nodes
    self.width = max(0, lanes.count * 2 - 1)
    self.height = row
  }

  func draw(into context: inout CanvasContext) {
    lines.draw(into: &context)
    let dot: Character = min(context.glyphTier, lines.tier) < .standard ? "*" : "●"
    for node in nodes {
      context.setCell(at: node.point, character: dot, foreground: node.color)
    }
  }
}
