import SwiftTUI

@main
struct ChartGalleryApp: App, SwiftTUICommand {
  nonisolated static let configuration = CommandConfiguration(
    commandName: "chart-gallery",
    abstract: "Browse the charts in SwiftTUICharts.",
    discussion: """
      Use the arrow keys to choose a chart. Press Space or click the stage to move the \
      chart to its next reading.
      """)

  @Argument(help: "The chart to open first.")
  var chart: GalleryChart = .allCases[0]

  @OptionGroup var catalog: CatalogOptions

  @OptionGroup(title: "SwiftTUI Options") var swiftTUIOptions: SwiftTUIOptions

  var body: some Scene {
    WindowGroup { GalleryScreen(initial: chart) }
      .exitOnKeys([KeyPress(.character("q")), KeyPress(.character("c"), modifiers: .ctrl)])
  }
}

struct CatalogOptions: ParsableArguments {
  @Flag(help: "List the available charts and exit.")
  var list = false

  mutating func validate() throws {
    if list {
      throw CleanExit.message(GalleryChart.allCases.map(\.rawValue).joined(separator: "\n"))
    }
  }
}
