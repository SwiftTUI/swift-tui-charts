import Foundation
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import SwiftTUICharts

@MainActor
struct DenseDashboardQualificationTests {
  @Test("STUI-302: dense public line charts retain raster profiles and accessible summaries")
  func denseDashboards() {
    for size in [CellSize(width: 80, height: 24), CellSize(width: 160, height: 60)] {
      for seriesCount in [1, 8, 32] {
        let series = (0..<seriesCount).map { index in
          LineChartSeries(
            "Series \(index)",
            points: (0..<64).map { x in
              LineChartPoint(x: Double(x), y: sin(Double(x + index * 3) / 7) * Double(index + 1))
            }, style: index % 3 == 0 ? .area : index % 3 == 1 ? .line : .step,
            tone: index.isMultiple(of: 2) ? .automatic : .success)
        }
        let chart = LineChart(
          series: series, height: size.height - 5, width: size.width,
          label: { Text("Dense dashboard") }, summary: { Text("\(seriesCount) streams") }
        )
        .chartLegend(.hidden)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        let renderer = ContractTestRenderer()
        var durations: [Double] = []
        var snapshot: RenderSnapshot?
        for _ in 0..<3 {
          let start = ContinuousClock.now
          snapshot = renderer.render(
            chart, context: .init(identity: Identity(components: ["dense"])),
            proposal: .init(width: size.width, height: size.height))
          let elapsed = start.duration(to: .now).components
          durations.append(Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15)
        }
        guard let snapshot else {
          Issue.record("missing snapshot")
          return
        }
        let hashes = RenderedTextFixtureTerminalConfiguration.supported.map { configuration in
          let output = TerminalSurfaceRenderer(capabilityProfile: configuration.capabilityProfile)
            .render(snapshot.rasterSurface)
          return output.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) {
            ($0 ^ UInt64($1)) &* 0x100_0000_01b3
          }
        }
        #expect(snapshot.rasterSurface.size == size)
        let key = "\(size.width)x\(size.height)/\(seriesCount)"
        #expect(hashes == Self.expectedRasterHashes[key])
        #expect(snapshot.diagnostics.counts.resolvedNodes < size.width * size.height / 4)
        let nodes = snapshot.semanticSnapshot.accessibilityNodes
        #expect(nodes.count < 40)
        #expect(nodes.contains { $0.label == "Dense dashboard" })
        #expect(nodes.contains { $0.label == "\(seriesCount) streams" })
        #expect(nodes.contains { $0.label == "\(seriesCount * 64) data records" })
        #expect(
          nodes.contains {
            $0.label == "Data position" && $0.control?.maximum == Double(seriesCount * 64)
          })
        #expect(!nodes.contains { $0.role == .image })
        #expect(snapshot.semanticSnapshot.focusRegions.isEmpty)
        print(
          "DENSE|\(key)|nodes=\(snapshot.diagnostics.counts.resolvedNodes)|ms=\(durations.sorted()[1])|hashes=\(hashes)"
        )
      }
    }
  }

  // Reviewed for SwiftTUI 0.19.3: stack centring (STUI-1212) puts the odd
  // leftover row below a one-row axis tick that sits beside a value label
  // wrapped onto two rows, so the tick moves from the label's second row to
  // its first. The 8- and 32-series cases also include step series with rounded
  // corners and continuous levels (STUI-1633). All five profiles cover glyphs,
  // spaces and color escapes.
  private static let expectedRasterHashes: [String: [UInt64]] = [
    "80x24/1": [
      1_311_056_727_450_637_736, 7_820_349_031_056_806_154, 13_722_857_513_170_911_528,
      9_717_755_642_844_392_715, 17_731_546_523_261_781_478,
    ],
    "80x24/8": [
      5_960_207_462_155_642_891, 7_045_509_936_557_401_172, 11_605_059_839_091_809_713,
      1_209_560_466_833_628_989, 18_119_746_230_695_077_878,
    ],
    "80x24/32": [
      4_715_427_032_800_738_877, 16_498_193_003_878_602_186, 3_252_329_269_648_427_011,
      13_448_135_336_720_520_683, 5_268_648_891_983_628_840,
    ],
    "160x60/1": [
      7_480_026_713_287_567_894, 2_061_943_888_413_932_746, 3_252_835_579_093_860_262,
      18_067_518_161_230_110_093, 9_281_077_088_047_937_012,
    ],
    "160x60/8": [
      16_765_534_029_004_122_449, 13_751_416_149_803_985_515, 13_004_949_030_970_280_036,
      3_476_705_240_500_167_495, 10_779_149_018_568_678_324,
    ],
    "160x60/32": [
      9_832_136_534_334_853_295, 4_028_548_944_066_662_667, 12_802_665_158_333_829_436,
      202_038_951_228_269_980, 967_206_242_521_878_005,
    ],
  ]
}
