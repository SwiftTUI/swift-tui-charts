import SwiftTUICharts
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@MainActor
@Suite
struct ChartDataViewTests {
  @Test("review equality tracks the records and title")
  func reviewInputs() {
    let records = [ChartDataRecord("First", value: 1)]
    let review = ChartDataView(records, title: "Review")
    #expect(review == ChartDataView(records, title: "Review"))
    #expect(review != ChartDataView(records, title: "Other"))
    #expect(review != ChartDataView([.init("First", value: 2)], title: "Review"))
  }

  @Test("a mounted review observes new units, replacement records and position changes")
  func reviewUpdates() throws {
    let host = try RunLoopTestHarness(size: .init(width: 80, height: 15)) {
      UpdatingReview()
    }
    defer { host.shutdown() }
    func current(_ text: String) -> Bool { host.lines.contains { $0.contains("Current: " + text) } }
    #expect(current("First, Value 1.0, ms"))
    try host.press(KeyPress(.character("u")))
    #expect(current("First, Value 1.0, s"))
    try host.press(KeyPress(.character("r")))
    #expect(current("New, Value 3.0, s"))
    try host.press(KeyPress(.tab))
    try host.press(KeyPress(.arrowRight))
    #expect(current("Second, Value 2.0, s"))
  }

  @Test(
    "semantic data has bounded output at one-row chart heights", arguments: [3, 1_000, 100_000])
  func boundedRepresentation(count: Int) throws {
    let artifacts = ContractTestRenderer().render(
      Sparkline("Traffic", values: (0..<count).map(Double.init)).chartDataUnit("requests"),
      context: ContractTestContext(identity: testIdentity("BoundedChartData")),
      proposal: .init(width: 40, height: 2))
    let nodes = artifacts.semanticSnapshot.accessibilityNodes
    let position = try #require(nodes.first { $0.label == "Data position" })
    #expect(position.control?.minimum == 1)
    #expect(position.control?.maximum == Double(count))
    #expect(position.control?.value == .number(1))
    #expect(position.properties?.valueDescription == "Sample 1, Value 0.0, requests")
    #expect(nodes.count < 40)
    #expect(artifacts.semanticSnapshot.focusRegions.isEmpty)
    #expect(nodes.contains { $0.label == "Current: Sample 1, Value 0.0, requests" })
  }

  @Test("empty, missing and precise source records retain their meaning")
  func sourceMeaning() throws {
    let empty = ContractTestRenderer().render(
      ChartDataView([]),
      context: ContractTestContext(identity: testIdentity("EmptyData")),
      proposal: .init(width: 40, height: 12))
    #expect(empty.semanticSnapshot.accessibilityNodes.contains { $0.label == "No data" })
    #expect(!empty.semanticSnapshot.accessibilityNodes.contains { $0.label == "Data position" })
    let missing = ContractTestRenderer().render(
      ChartDataView([.init("Missing", value: .nan)]),
      context: ContractTestContext(identity: testIdentity("MissingData")),
      proposal: .init(width: 40, height: 12))
    #expect(
      missing.semanticSnapshot.accessibilityNodes.contains {
        $0.label == "Current: Missing, Missing data"
      })
    let exact = ContractTestRenderer().render(
      ChartDataView([
        .init("Monday", value: 1.23456789, series: "Traffic", detail: "Measured", unit: "requests")
      ]).chartDataUnit("ignored"),
      context: ContractTestContext(identity: testIdentity("ExactData")),
      proposal: .init(width: 60, height: 12))
    #expect(
      exact.semanticSnapshot.accessibilityNodes.contains {
        $0.label == "Current: Monday, Series Traffic, Value 1.23456789, requests, Measured"
      })
  }
}

private struct UpdatingReview: View {
  @State private var unit = "ms"
  @State private var first = ChartDataRecord("First", value: 1)

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Update").focusable()
        .onKeyPress(.character("u")) { _ in
          unit = "s"
          return .handled
        }
        .onKeyPress(.character("r")) { _ in
          first = ChartDataRecord("New", value: 3)
          return .handled
        }
      ChartDataView([first, .init("Second", value: 2)], title: "Review")
        .chartDataUnit(unit)
    }
  }
}
