import Foundation
import SwiftTUI
import SwiftTUICharts
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import ChartGallery

/// A scene that still had a frame armed when a test stopped stepping it.
private struct SceneDidNotSettle: Error {}

/// The root of the repository: this file is three directories below it.
private let repositoryRoot = URL(filePath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// The rows of each chart with each reading, at the size that the chart takes for itself.
/// A render of a chart is slow in a debug build, so each is rendered once.
@MainActor private var renderedCharts: [String: [String]] = [:]

// These tests don't wait for lengths of time. The harness has a virtual clock, and `settle`
// steps the scene from one armed frame to the next until it comes to rest.
//
// A change of reading runs inside `withAnimation`. A chart that animates its values arms a
// frame for every step of that animation, and a chart that doesn't arms none. Most tests build
// the screen with no animation, so a press of Space is one frame either way, and they read the
// screen at rest. `animatedReading` runs the animation of the app to its end and expects the
// same screen.
@MainActor
@Suite("The chart gallery")
struct GalleryTests {
  private typealias Terminal = RunLoopTestHarness<GalleryScreen>

  private static let standard = CellSize(width: 80, height: 24)
  private static let readings = Microgrid.readings.count

  /// A gallery that changes its reading at once.
  private func gallery(
    _ chart: GalleryChart = .meter, size: CellSize = standard
  ) throws -> Terminal {
    try RunLoopTestHarness(size: size) { GalleryScreen(initial: chart, animation: nil) }
  }

  // MARK: Stepping

  /// Renders the frames that the scene has armed, one at a time, until it comes to rest.
  private func settle(_ terminal: Terminal) throws {
    for _ in 0..<600 where try !terminal.advanceToNextWake() { return }
    Issue.record("The scene has not come to rest after 600 frames")
    throw SceneDidNotSettle()
  }

  /// Presses Space and steps the scene to rest on the next reading.
  private func nextReading(_ terminal: Terminal) throws {
    try terminal.press(KeyPress(.space))
    try settle(terminal)
  }

  // MARK: Reading the screen

  private func shows(_ text: String, in terminal: Terminal) -> Bool {
    terminal.lines.contains { $0.contains(text) }
  }

  /// A row of the screen without the blank cells at its end.
  private func trimmed(_ line: String) -> String {
    String(line[..<(line.lastIndex { $0 != " " }.map(line.index(after:)) ?? line.startIndex)])
  }

  /// The rows of a chart at the size that the chart takes for itself.
  private func chartRows(_ chart: GalleryChart, _ dataset: Int) -> [String] {
    let key = "\(chart.rawValue) \(dataset)"
    if let rows = renderedCharts[key] { return rows }
    let rows = ViewTestRenderer().render(
      GalleryChartView(chart: chart, now: Microgrid.readings[dataset])
    ).rasterSurface.lines
    renderedCharts[key] = rows
    return rows
  }

  private func render(_ stage: ChartStage, in environment: EnvironmentValues = .init())
    -> RasterSurface
  {
    ViewTestRenderer().render(stage, context: .init(environmentValues: environment))
      .rasterSurface
  }

  /// The cell of the screen at which every cell of `block` shows, row for row, or `nil` when
  /// the screen doesn't show the whole block.
  private func place(of block: [String], in surface: RasterSurface) -> CellPoint? {
    let rows = block.map(Array.init)
    let width = rows.map(\.count).max() ?? 0
    let screen = surface.cells.map { $0.map(\.character) }
    guard !rows.isEmpty, rows.count <= screen.count, width <= surface.size.width else {
      return nil
    }
    for y in 0...(screen.count - rows.count) {
      for x in 0...(surface.size.width - width)
      where rows.indices.allSatisfy({ row in
        rows[row].indices.allSatisfy { screen[y + row][x + $0] == rows[row][$0] }
      }) {
        return CellPoint(x: x, y: y)
      }
    }
    return nil
  }

  /// The cells that have the background of the stage.
  private func stage(in surface: RasterSurface) -> CellRect? {
    var columns: [Int] = []
    var rows: [Int] = []
    for (y, row) in surface.cells.enumerated() {
      for (x, cell) in row.enumerated() where cell.style?.backgroundColor == Palette.stage {
        columns.append(x)
        rows.append(y)
      }
    }
    guard let left = columns.min(), let right = columns.max(), let top = rows.min(),
      let bottom = rows.max()
    else { return nil }
    return CellRect(
      origin: .init(x: left, y: top), size: .init(width: right - left + 1, height: bottom - top + 1)
    )
  }

  /// Presses and releases the primary button on a cell.
  private func click(_ point: CellPoint, in terminal: Terminal) throws {
    let location = Point(x: Double(point.x), y: Double(point.y))
    try terminal.send(MouseEvent(kind: .down(.primary), location: location))
    try terminal.send(MouseEvent(kind: .up(.primary), location: location))
  }

  // MARK: The catalog

  /// `ChartDataView` is the only public view without an entry. It isn't a chart: it is the
  /// review of the source data that every chart gives to assistive technology, with a
  /// stepper, buttons and a search field of its own. It is 72 cells wide, and its controls
  /// would take the keys of the gallery.
  private static let viewsWithoutEntry: Set = ["ChartDataView"]

  @Test("The catalog has an entry for every chart view and every series style in the public API")
  func catalogCoversTheLibrary() throws {
    // The baseline lists every public symbol, and the native gate fails when it is out of
    // date. A public view has a `body`, so a chart that is added to the library and not to
    // the gallery fails this test.
    let baseline = try String(
      contentsOf: repositoryRoot.appending(path: "docs/.public-api-baseline.txt"), encoding: .utf8)
    let symbols = baseline.split(separator: "\n").map { $0.split(separator: ".").map(String.init) }
    let views = Set(symbols.filter { $0.count == 3 && $0[2] == "body" }.map { $0[1] })
    #expect(views.count > Self.viewsWithoutEntry.count)
    #expect(views.isSuperset(of: Self.viewsWithoutEntry))
    #expect(Set(GalleryChart.allCases.map(\.view)) == views.subtracting(Self.viewsWithoutEntry))

    let styles = Set(
      symbols.filter { $0.count == 3 && $0[1] == "LineChartSeriesStyle" }.map { $0[2] })
    #expect(styles.count == 3)
    #expect(Set(GalleryChart.allCases.compactMap(\.seriesStyle)) == styles)
    for chart in GalleryChart.allCases {
      #expect((chart.seriesStyle != nil) == (chart.view == "LineChart"))
    }
  }

  @Test("The --list flag prints the name of every chart, and the argument selects the first one")
  func commandLine() throws {
    let names = [
      "meter", "threshold-gauge", "bar-chart", "column-chart", "comparison-chart",
      "bullet-chart", "stacked-bar-chart", "sparkline", "heat-strip", "calendar-heatmap",
      "line-chart", "area-chart", "step-chart", "timeline", "legend",
    ]
    #expect(GalleryChart.allCases.map(\.rawValue) == names)
    do {
      _ = try ChartGalleryApp.parseAsRoot(["--list"])
      Issue.record("--list did not end the command")
    } catch {
      #expect(ChartGalleryApp.message(for: error) == names.joined(separator: "\n"))
      #expect(ChartGalleryApp.exitCode(for: error) == .success)
    }

    #expect(ChartGalleryApp.configuration.commandName == "chart-gallery")
    #expect(try ChartGalleryApp.parse([]).chart == .meter)
    #expect(try ChartGalleryApp.parse(["step-chart"]).chart == .stepChart)
    #expect(throws: (any Error).self) { try ChartGalleryApp.parse(["pie-chart"]) }
  }

  @Test(
    "The code of an entry is the code that builds its chart, and fits the standard screen",
    arguments: GalleryChart.allCases)
  func code(_ chart: GalleryChart) throws {
    let source = try String(
      contentsOf: repositoryRoot.appending(path: "Gallery/Sources/ChartGallery/ChartStage.swift"),
      encoding: .utf8)
    // The code of an entry is the lines below its `snippet` comment that are indented as
    // far as the comment: the lines of its case of the `switch`.
    let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
    func indentation(_ line: Substring) -> Int { line.prefix { $0 == " " }.count }
    let marker = try #require(
      lines.firstIndex { $0.drop { $0 == " " } == "// snippet: \(chart.rawValue)" })
    let indent = indentation(lines[marker])
    let snippet = lines[(marker + 1)...].prefix { indentation($0) >= indent }
    #expect(snippet.map { String($0.dropFirst(indent)) }.joined(separator: "\n") == chart.code)

    // The code has six rows of 78 cells at 80 by 24, below the stage.
    let authored = chart.code.split(separator: "\n", omittingEmptySubsequences: false)
    #expect(authored.count <= 6)
    #expect(authored.allSatisfy { $0.count <= 78 })
    #expect(chart.codeLines(width: 78) == authored.map(String.init))
    // The description has the width of the stage, which is 52 cells beside the list at 76.
    #expect(chart.summary.count <= ChartStage.contentSize.width)
  }

  // A terminal of 54 columns is the narrowest that shows a whole chart. Its code has 52.
  @Test(
    "A narrow column breaks the code after a comma and changes nothing else",
    arguments: [52, 58, 64, 70, 77])
  func wrappedCode(_ width: Int) {
    for chart in GalleryChart.allCases {
      let lines = chart.codeLines(width: width)
      #expect(lines.allSatisfy { $0.count <= width }, "\(chart) at \(width)")
      // A break inside a string literal would leave a row with one quotation mark.
      #expect(lines.allSatisfy { $0.count { $0 == "\"" }.isMultiple(of: 2) }, "\(chart)")
      #expect(lines.joined().filter { $0 != " " } == chart.code.filter { !$0.isWhitespace })
      #expect(lines.count <= GalleryChart.codeHeight(width: width))
    }
  }

  @Test("Every reading has its own values, and the number of entries changes between them")
  func readings() {
    let log = Microgrid.readings
    #expect(log.count == 3)
    #expect(Set(log.map(\.moment)).count == log.count)
    // Each of these charts gains or loses entries, samples or points from one reading to
    // the next.
    #expect(log.map(\.units.count) == [5, 6, 4])
    #expect(log.map(\.sources.count) == [3, 3, 4])
    #expect(log.map(\.mix.count) == [3, 2, 3])
    #expect(log.map(\.windSpeed.count) == [30, 36, 48])
    #expect(log.map(\.yield.count) == [69, 168, 278])
    #expect(log.map(\.used.count) == [9, 13, 17])
    #expect(log.map(\.plan.count) == [7, 6, 6])
    #expect(log.map(\.events.count) == [3, 4, 5])
    #expect(log.map(\.online.count) == [3, 2, 3])
    // The log starts on Monday 5 January 2026, and the series of a reading end on its day.
    func day(_ date: Date?) -> [Int?] {
      let parts = date.map {
        Microgrid.calendar.dateComponents([.year, .month, .day, .weekday], from: $0)
      }
      return [parts?.year, parts?.month, parts?.day, parts?.weekday]
    }
    #expect(day(log[0].yield.first?.date) == [2026, 1, 5, 2])
    #expect(
      log.map { day($0.yield.last?.date) } == [
        [2026, 3, 14, 7], [2026, 6, 21, 1], [2026, 10, 9, 6],
      ])
    #expect(log.map(\.moment) == ["14 Mar 06:00", "21 Jun 13:00", "09 Oct 21:00"])
    for reading in log {
      #expect(reading.used.last?.x == reading.yield.last?.date.timeIntervalSinceReferenceDate)
    }

    for chart in GalleryChart.allCases {
      let charts = (0..<log.count).map { chartRows(chart, $0) }
      #expect(Set(charts).count == log.count, "\(chart) draws each reading differently")
      #expect(charts.map(\.count).max() == chart.height, "\(chart) has the rows of its tallest")
    }
  }

  // MARK: The stage on its own

  @Test(
    "The stage draws one whole chart on its background at the standard size",
    arguments: GalleryChart.allCases)
  func standaloneStage(_ chart: GalleryChart) throws {
    var frames: [[String]] = []
    for dataset in 0..<Self.readings {
      let surface = render(ChartStage(chart: chart, dataset: dataset))
      #expect(surface.size == ChartStage.standardSize)
      #expect(surface.size == CellSize(width: 56, height: 14))

      // The chart fits in the space that the stage has for it, and is in the middle.
      let rows = chartRows(chart, dataset)
      let width = rows.map(\.count).max() ?? 0
      #expect(width <= ChartStage.contentSize.width, "\(width) cells wide")
      #expect(rows.count <= ChartStage.contentSize.height, "\(rows.count) rows")
      let origin = try #require(place(of: rows, in: surface), "reading \(dataset) is whole")
      #expect(abs(origin.x - (surface.size.width - width - origin.x)) <= 1)
      #expect(abs(origin.y - (surface.size.height - rows.count - origin.y)) <= 1)

      // A shared stack cell and each true-color heat mark paint their own
      // background. Compare every cell to the unframed chart on the same
      // palette. Elsewhere the stage must show through unchanged.
      let marks = ViewTestRenderer().render(
        GalleryChartView(chart: chart, now: Microgrid.readings[dataset])
          .fixedSize()
          .foregroundStyle(Palette.text)
          .environment(\.terminalAppearance, Palette.appearance)
      ).rasterSurface
      for (y, row) in surface.cells.enumerated() {
        let dy = y - origin.y
        let chartRow = marks.cells.indices.contains(dy) ? marks.cells[dy] : []
        let expected = row.indices.map { x -> Color in
          let dx = x - origin.x
          if chartRow.indices.contains(dx), let paint = chartRow[dx].style?.backgroundColor {
            return paint
          }
          return Palette.stage
        }
        #expect(row.map { $0.style?.backgroundColor } == expected, "reading \(dataset), row \(y)")
      }

      // Every mark and every letter stands out from the stage.
      for cell in surface.cells.joined() where cell.character != " " {
        let ink = try #require(cell.style?.foregroundColor)
        #expect(ink.contrastRatio(to: Palette.stage) >= 3, "\(cell.character)")
      }
      frames.append(surface.lines)
    }
    #expect(Set(frames).count == Self.readings)
  }

  @Test("A stage takes the size and the reading that it is given, in a terminal of any colors")
  func stageInputs() {
    let first = render(ChartStage(chart: .barChart))
    // An index outside the readings wraps round.
    #expect(render(ChartStage(chart: .barChart, dataset: Self.readings)) == first)
    #expect(
      render(ChartStage(chart: .barChart, dataset: -1))
        == render(ChartStage(chart: .barChart, dataset: Self.readings - 1)))

    // A smaller stage keeps the top leading corner of the chart, where its title is.
    let small = render(ChartStage(chart: .lineChart, size: .init(width: 40, height: 8)))
    #expect(small.size == CellSize(width: 40, height: 8))
    #expect(small.lines[0].hasPrefix(chartRows(.lineChart, 0)[0].prefix(30)))

    // The stage brings its own colors: those of the terminal don't reach the chart.
    var light = EnvironmentValues()
    light.terminalAppearance = TerminalAppearance(
      foregroundColor: .black, backgroundColor: .white, tintColor: .blue)
    for chart in [GalleryChart.barChart, .thresholdGauge, .lineChart, .timeline] {
      #expect(render(ChartStage(chart: chart), in: light) == render(ChartStage(chart: chart)))
    }
  }

  // MARK: The screen

  /// What every screen shows for a chart and a reading, at any size that holds a whole chart.
  /// Returns the place of the stage.
  @discardableResult
  private func expectScreen(
    _ terminal: Terminal, shows chart: GalleryChart, reading dataset: Int, size: CellSize
  ) throws -> CellRect {
    let lines = terminal.lines
    let all = GalleryChart.allCases
    let index = all.firstIndex(of: chart) ?? 0
    let context = Comment(rawValue: "\(chart), reading \(dataset), \(size.width) by \(size.height)")
    let hasList = size.width >= 76
    let stageWidth = size.width - 2 - (hasList ? 22 : 0)

    #expect(lines.count == size.height, context)
    #expect(lines.allSatisfy { $0.count == size.width }, context)
    #expect(lines[0].hasPrefix(" MICROGRID"), context)
    #expect(trimmed(lines[0]).hasSuffix("\(index + 1) / \(all.count)"), context)
    #expect(lines[size.height - 1].hasPrefix(" ↑↓ browse"), context)
    #expect(trimmed(lines[size.height - 1]).hasSuffix("q quit"), context)

    // The stage reaches the right edge, beside the list when there is one.
    let stage = try #require(stage(in: terminal.frame), context)
    #expect(stage.origin.x == size.width - 1 - stageWidth, context)
    #expect(stage.size.width == stageWidth, context)
    #expect(stage.size.height >= chart.height, context)
    #expect(lines.contains { $0.contains("▸ " + chart.title) } == hasList, context)

    // The name of the chart and the reading are on the row above the stage or, with the
    // description between them, on the row above that.
    let moment = Microgrid.readings[dataset].moment
    let title = try #require(lines.firstIndex { $0.contains(moment) }, context)
    #expect(lines[title].contains(chart.title), context)
    #expect(trimmed(lines[title]).hasSuffix("\(moment)  \(dataset + 1)/\(Self.readings)"), context)
    let hasSummary = stage.origin.y == title + 2
    #expect(hasSummary || stage.origin.y == title + 1, context)
    #expect(lines[title + 1].contains(chart.summary) == hasSummary, context)

    // The whole chart is on the stage.
    let rows = chartRows(chart, dataset)
    let origin = try #require(place(of: rows, in: terminal.frame), context)
    #expect(origin.x >= stage.origin.x && origin.y >= stage.origin.y, context)
    #expect(origin.x + (rows.map(\.count).max() ?? 0) <= stage.maxX, context)
    #expect(origin.y + rows.count <= stage.maxY, context)

    // The code starts on the row below the stage.
    let code = chart.codeLines(width: size.width - 2)
    #expect(trimmed(lines[stage.maxY]).hasPrefix(" " + code[0]), context)
    return stage
  }

  @Test("At 80 by 24 every chart is whole with all its code, and Space changes its reading")
  func standardScreen() throws {
    let terminal = try gallery()
    defer { terminal.shutdown() }
    let all = GalleryChart.allCases
    for chart in all {
      // The stage has its standard size. The list has rows 1 to 15, and a rule divides it
      // from the stage.
      let stage = try expectScreen(terminal, shows: chart, reading: 0, size: Self.standard)
      #expect(stage == CellRect(origin: .init(x: 23, y: 3), size: ChartStage.standardSize))
      for (row, entry) in all.enumerated() {
        let mark = entry == chart ? " ▸ " : "   "
        #expect(terminal.lines[row + 1].hasPrefix(mark + entry.title), "\(entry) is listed")
        #expect(Array(terminal.lines[row + 1])[21] == "│")
      }
      #expect(terminal.lines[2].contains(chart.summary))
      let code = chart.code.split(separator: "\n")
      for (row, line) in code.enumerated() {
        #expect(trimmed(terminal.lines[17 + row]) == " " + line, "\(chart), row \(row) of the code")
      }

      // Space moves the chart to each reading in turn and round to the first. The entry
      // and its code stay.
      let first = terminal.frame
      var seen = [first.lines]
      for dataset in 1..<Self.readings {
        try nextReading(terminal)
        try expectScreen(terminal, shows: chart, reading: dataset, size: Self.standard)
        #expect(!seen.contains(terminal.lines), "\(chart), reading \(dataset)")
        seen.append(terminal.lines)
        #expect(trimmed(terminal.lines[17]) == " " + code[0])
      }
      try nextReading(terminal)
      #expect(terminal.frame == first, "\(chart) is back at its first reading")

      try terminal.press(KeyPress(.arrowDown))
    }

    // The arrow keys wrap round at both ends.
    try expectScreen(terminal, shows: all[0], reading: 0, size: Self.standard)
    try terminal.press(KeyPress(.arrowUp))
    try expectScreen(terminal, shows: all[all.count - 1], reading: 0, size: Self.standard)
    try terminal.press(KeyPress(.arrowUp))
    try expectScreen(terminal, shows: all[all.count - 2], reading: 0, size: Self.standard)
  }

  @Test(
    "A wide and a narrow terminal show every chart whole, with a list only where it fits",
    arguments: [CellSize(width: 120, height: 36), CellSize(width: 60, height: 20)])
  func fitsTerminal(_ size: CellSize) throws {
    let terminal = try gallery(size: size)
    defer { terminal.shutdown() }
    for chart in GalleryChart.allCases {
      try expectScreen(terminal, shows: chart, reading: 0, size: size)
      try terminal.press(KeyPress(.arrowDown))
    }
    // A change of reading keeps the chart whole.
    try nextReading(terminal)
    try expectScreen(terminal, shows: .meter, reading: 1, size: size)
  }

  @Test("The list shows in the narrowest terminal that has room for it and a whole chart")
  func listWidth() throws {
    for size in [CellSize(width: 76, height: 24), CellSize(width: 75, height: 24)] {
      let terminal = try gallery(.lineChart, size: size)
      defer { terminal.shutdown() }
      try expectScreen(terminal, shows: .lineChart, reading: 0, size: size)
      #expect(shows(GalleryChart.lineChart.summary, in: terminal))
    }
    // The widest chart is whole in a terminal of 54 columns.
    let size = CellSize(width: 54, height: 16)
    let terminal = try gallery(.stepChart, size: size)
    defer { terminal.shutdown() }
    try expectScreen(terminal, shows: .stepChart, reading: 0, size: size)
  }

  @Test("The animation of the app ends on the screen of the next reading")
  func animatedReading() throws {
    // The bar chart has five bars in its first reading and six in its second.
    let still = try gallery(.barChart)
    defer { still.shutdown() }
    try nextReading(still)

    let terminal = try RunLoopTestHarness(size: Self.standard) {
      GalleryScreen(initial: .barChart)
    }
    defer { terminal.shutdown() }
    try terminal.press(KeyPress(.space))
    // The name of the reading follows the key at once, whatever the chart does.
    #expect(shows("21 Jun 13:00  2/3", in: terminal))
    try settle(terminal)
    #expect(terminal.frame == still.frame)
    try expectScreen(terminal, shows: .barChart, reading: 1, size: Self.standard)
  }

  @Test(
    "The animation of the app presents frames between two readings and ends on the next one",
    arguments: [GalleryChart.meter, .barChart])
  func animatedFrames(_ chart: GalleryChart) throws {
    // The meters have the same marks in every reading. The bar chart has five bars in its
    // first reading and six in its second.
    let still = try gallery(chart)
    defer { still.shutdown() }
    let first = still.frame
    try nextReading(still)
    let second = still.frame

    let terminal = try RunLoopTestHarness(size: Self.standard) {
      GalleryScreen(initial: chart)
    }
    defer { terminal.shutdown() }
    #expect(terminal.frame == first)
    try terminal.press(KeyPress(.space))
    var frames = [terminal.frame]
    for _ in 0..<600 where try terminal.advanceToNextWake() {
      frames.append(terminal.frame)
    }
    #expect(terminal.nextWake == nil)

    // The frames in flight show neither reading, and the marks move from one frame to the
    // next: the frames differ from each other and not only from the two readings.
    let between = frames.filter { $0 != first && $0 != second }
    var distinct: [RasterSurface] = []
    for frame in between where !distinct.contains(frame) {
      distinct.append(frame)
    }
    #expect(distinct.count >= 5)
    // A fade of a new row changes colors and not glyphs. The filled cells of the bars change
    // from frame to frame, so the bars themselves are in flight.
    let filled = frames.map { frame in frame.lines.joined().count { $0 == "█" } }
    #expect(Set(filled).count > 3)
    // The name of the reading and the values of the chart are the new ones on every frame.
    #expect(
      frames.allSatisfy { frame in frame.lines.contains { $0.contains("21 Jun 13:00  2/3") } })
    #expect(frames.last == second)
  }

  @Test(
    "A click on the stage moves the chart to the next reading, and a click on a name selects it")
  func pointer() throws {
    let terminal = try gallery(.barChart)
    defer { terminal.shutdown() }
    let stage = try #require(stage(in: terminal.frame))
    try click(CellPoint(x: stage.origin.x + 2, y: stage.origin.y + 1), in: terminal)
    try settle(terminal)
    try expectScreen(terminal, shows: .barChart, reading: 1, size: Self.standard)

    // A new chart starts at the first reading, and the keys go on from it.
    let row = try #require(terminal.lines.firstIndex { $0.contains("  Timeline") })
    try click(CellPoint(x: 4, y: row), in: terminal)
    try expectScreen(terminal, shows: .timeline, reading: 0, size: Self.standard)
    try terminal.press(KeyPress(.arrowDown))
    try expectScreen(terminal, shows: .legend, reading: 0, size: Self.standard)
  }

  @Test("A short terminal keeps the chart whole, and gives up the description and then code")
  func shortTerminal() throws {
    // The step chart has twelve rows and six lines of code.
    let terminal = try gallery(.stepChart, size: .init(width: 80, height: 20))
    defer { terminal.shutdown() }
    let code = GalleryChart.stepChart.codeLines(width: 78)
    func codeRows() -> Int {
      code.count { line in terminal.lines.contains { trimmed($0) == " " + line } }
    }
    #expect(place(of: chartRows(.stepChart, 0), in: terminal.frame) != nil)
    #expect(!shows(GalleryChart.stepChart.summary, in: terminal))
    #expect(codeRows() == 4)
    #expect(shows(code[4] + " …", in: terminal))

    // The list shows the rows around the selection.
    #expect(shows("▸ Step chart", in: terminal))
    #expect(!shows("  Meter", in: terminal))
    #expect(shows("  Legend", in: terminal))

    try terminal.resize(to: .init(width: 80, height: 15))
    #expect(place(of: chartRows(.stepChart, 0), in: terminal.frame) != nil)
    #expect(codeRows() == 0)
    #expect(terminal.lines[14].contains("q quit"))

    // The timeline has eight rows and one line of code, so its description has a row.
    try terminal.resize(to: .init(width: 80, height: 20))
    try terminal.press(KeyPress(.arrowDown))
    #expect(shows(GalleryChart.timeline.summary, in: terminal))
    #expect(shows("Timeline(now.events)", in: terminal))

    // The legend has five rows and four lines of code, so a terminal of thirteen rows has
    // all of its entry.
    try terminal.resize(to: .init(width: 80, height: 13))
    try terminal.press(KeyPress(.arrowDown))
    #expect(place(of: chartRows(.legend, 0), in: terminal.frame) != nil)
    #expect(shows(GalleryChart.legend.summary, in: terminal))
    for line in GalleryChart.legend.codeLines(width: 78) {
      #expect(terminal.lines.contains { trimmed($0) == " " + line })
    }
  }

  @Test("A terminal that is too small for a chart keeps the title of the chart and the keys")
  func smallTerminal() throws {
    let terminal = try gallery(.lineChart, size: .init(width: 32, height: 9))
    defer { terminal.shutdown() }
    #expect(terminal.lines.count == 9)
    #expect(terminal.lines[0].hasPrefix(" MICROGRID"))
    #expect(shows("Line chart", in: terminal))
    // The chart keeps its top leading corner.
    #expect(shows("Energy per day (kWh)", in: terminal))
    #expect(terminal.lines[8].hasPrefix(" ↑↓ browse  Space next  q quit"))
    try terminal.press(KeyPress(.arrowDown))
    #expect(shows("Area chart", in: terminal))
    try nextReading(terminal)
    #expect(shows("2/3", in: terminal))

    try terminal.resize(to: .init(width: 20, height: 4))
    #expect(terminal.lines[3].hasPrefix(" ↑↓ Space q"))
  }
}
