import SwiftTUI

/// The gallery: a list of every chart, and a stage that shows the selected one with a line
/// that describes it and the code that builds it.
///
/// Every chart draws a reading from the log of an island microgrid. Space or a click on the
/// stage moves the chart to the next reading inside `withAnimation`, so a chart that can
/// animate its values travels from one reading to the next.
///
/// The screen fills the terminal. The stage takes the rows that the other parts leave. The
/// list is left out of a terminal that is too narrow for it and a whole chart, and in a short
/// terminal the description goes first and then lines of the code, so the chart stays whole.
struct GalleryScreen: View {
  @Environment(\.terminalSize) private var terminalSize
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var selection: GalleryChart
  @State private var dataset = 0

  private let animation: Animation?
  private let listWidth = 19

  /// - Parameters:
  ///   - initial: The chart that is selected at first.
  ///   - animation: The animation of a change of reading, or `nil` for a change at once.
  init(
    initial: GalleryChart, animation: Animation? = .easeInOut(duration: .milliseconds(500))
  ) {
    _selection = State(initialValue: initial)
    self.animation = animation
  }

  var body: some View {
    let layout = self.layout
    VStack(alignment: .leading, spacing: 0) {
      heading
      if layout.isSpaced { Text(" ") }
      HStack(alignment: .top, spacing: 1) {
        if showsList {
          list(height: layout.mainHeight)
          Text(Array(repeating: "│", count: layout.mainHeight).joined(separator: "\n"))
            .foregroundStyle(Palette.edge)
        }
        VStack(alignment: .leading, spacing: 0) {
          HStack(spacing: 1) {
            Text(selection.title).bold().foregroundStyle(Palette.accent)
            Spacer(minLength: 1)
            Text(readingLabel).foregroundStyle(Palette.muted)
          }
          .lineLimit(1)
          .frame(width: stageWidth)
          // The animation of a new reading belongs to the chart. The name of the reading
          // follows the key at once.
          .transaction { $0.disablesAnimations = true }
          if layout.showsSummary {
            Text(selection.summary).lineLimit(1)
              .frame(width: stageWidth, alignment: .leading)
          }
          ChartStage(
            chart: selection, dataset: dataset,
            size: CellSize(width: stageWidth, height: layout.stageHeight)
          )
          .onTapGesture { advance() }
        }
      }
      Text(layout.code.joined(separator: "\n")).lineLimit(layout.codeHeight)
        .foregroundStyle(Palette.code)
        .frame(width: contentWidth, height: layout.codeHeight, alignment: .topLeading)
      if layout.isSpaced { Text(" ") }
      Text(help).lineLimit(1).foregroundStyle(Palette.muted)
    }
    .foregroundStyle(Palette.text)
    .padding(.horizontal, 1)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Palette.screen)
    .environment(\.terminalAppearance, Palette.appearance)
    .focusable()
    .onKeyPress { key in
      switch key.key {
      case .arrowUp: browse(-1)
      case .arrowDown: browse(1)
      case .space: advance()
      default: return .ignored
      }
      return .handled
    }
  }

  // MARK: Layout

  /// The rows that the parts of the screen take in a terminal of the present height.
  private struct Layout {
    /// Whether a blank row follows the heading and another precedes the keys.
    var isSpaced = false
    var showsSummary = false
    var stageHeight = 1
    /// The lines of the code that show, and the rows that the code has.
    var code: [String] = []
    var codeHeight = 0

    /// The rows of the list: the name of the chart, the description and the stage.
    var mainHeight: Int { 1 + (showsSummary ? 1 : 0) + stageHeight }
  }

  private var index: Int { GalleryChart.allCases.firstIndex(of: selection) ?? 0 }
  private var contentWidth: Int { max(1, terminalSize.width - 2) }

  /// The list is left out of a terminal that is too narrow for it and a whole chart.
  private var showsList: Bool {
    contentWidth - listWidth - 3 >= ChartStage.contentSize.width
  }

  private var stageWidth: Int {
    max(1, contentWidth - (showsList ? listWidth + 3 : 0))
  }

  private var layout: Layout {
    let code = selection.codeLines(width: contentWidth)
    // The rows that the heading, the name of the chart and the keys leave.
    let rows = terminalSize.height - 3
    var layout = Layout()

    // In a tall terminal the code has the rows of the longest code, so the stage keeps its
    // height from one chart to the next.
    let reserved = GalleryChart.codeHeight(width: contentWidth)
    let stage = rows - reserved - 1
    if stage >= ChartStage.standardSize.height {
      layout.isSpaced = stage - 2 >= ChartStage.standardSize.height
      layout.showsSummary = true
      layout.stageHeight = stage - (layout.isSpaced ? 2 : 0)
      layout.code = code
      layout.codeHeight = reserved
      return layout
    }

    // In a short terminal the chart comes first. The code has the rows that the whole chart
    // leaves, and the description shows when a row is left for it.
    layout.codeHeight = max(0, min(code.count, rows - selection.height))
    layout.code = Array(code.prefix(layout.codeHeight))
    if layout.codeHeight < code.count, let last = layout.code.indices.last {
      layout.code[last] += " …"
    }
    let rest = rows - layout.codeHeight
    layout.showsSummary = rest > selection.height
    layout.stageHeight = max(1, rest - (layout.showsSummary ? 1 : 0))
    return layout
  }

  private var readingLabel: String {
    let count = Microgrid.readings.count
    return "\(Microgrid.readings[dataset % count].moment)  \(dataset % count + 1)/\(count)"
  }

  /// The keys, on one line. A narrow terminal has a shorter form.
  private var help: String {
    if contentWidth >= 50 { return "↑↓ browse   Space or click: next reading   q quit" }
    if contentWidth >= 30 { return "↑↓ browse  Space next  q quit" }
    return "↑↓ Space q"
  }

  // MARK: Parts

  private var heading: some View {
    HStack(spacing: 1) {
      Text("MICROGRID").bold().foregroundStyle(Palette.accent)
      if contentWidth >= 40 { Text("/  SwiftTUI Charts") }
      Spacer(minLength: 1)
      Text("\(index + 1) / \(GalleryChart.allCases.count)").foregroundStyle(Palette.muted)
    }
    .lineLimit(1)
    .frame(width: contentWidth)
  }

  /// The names of the charts. A list that is taller than its rows shows the rows around the
  /// selection.
  private func list(height: Int) -> some View {
    let all = GalleryChart.allCases
    let top = min(max(0, index - height / 2), max(0, all.count - height))
    return VStack(alignment: .leading, spacing: 0) {
      ForEach(all[top..<min(all.count, top + height)], id: \.self) { entry in
        if entry == selection {
          Text("▸ " + entry.title).bold().foregroundStyle(Palette.screen)
            .frame(width: listWidth, alignment: .leading)
            .background(Palette.accent)
        } else {
          Text("  " + entry.title)
            .frame(width: listWidth, alignment: .leading)
            .onTapGesture { select(entry) }
        }
      }
    }
    .frame(width: listWidth, height: height, alignment: .topLeading)
  }

  // MARK: Actions

  private func browse(_ step: Int) {
    let all = GalleryChart.allCases
    select(all[(index + step + all.count) % all.count])
  }

  /// A new chart starts at the first reading.
  private func select(_ entry: GalleryChart) {
    selection = entry
    dataset = 0
  }

  /// Moves the chart on the stage to the next reading. The change is animated, so a chart
  /// that can animate its values travels to the new ones.
  private func advance() {
    withAnimation(reduceMotion ? nil : animation) {
      dataset = (dataset + 1) % Microgrid.readings.count
    }
  }
}
