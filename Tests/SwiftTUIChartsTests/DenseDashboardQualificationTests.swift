import Foundation
import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import SwiftTUICharts

@MainActor
struct DenseDashboardQualificationTests {
  @Test("fixture profiles reach chart bodies before writing terminal output")
  func layoutProfiles() {
    struct Profile: View {
      @Environment(\.glyphTier) private var tier
      @Environment(\.colorLevel) private var level
      var body: some View { Text("\(tier.rawValue) \(level.rawValue)") }
    }
    let renderer = ContractTestRenderer()
    for configuration in RenderedTextFixtureTerminalConfiguration.supported {
      let profile = configuration.capabilityProfile
      let result = renderer.render(
        Profile(), context: .init(environmentValues: configuration.environment()))
      #expect(
        result.rasterSurface.lines == [
          "\(profile.glyphTier.rawValue) \(profile.colorLevel.rawValue)"
        ])
    }
  }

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
        var snapshot: RenderResult?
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
          let profiled = renderer.render(
            chart,
            context: .init(
              identity: Identity(components: ["dense"]),
              environmentValues: configuration.environment()),
            proposal: .init(width: size.width, height: size.height))
          let output = TerminalSurfaceRenderer(capabilityProfile: configuration.capabilityProfile)
            .render(profiled.rasterSurface)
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
  // spaces and color escapes. STUI-1631 and STUI-1632 reserve complete tick
  // labels and draw the full requested plot width.
  private static let expectedRasterHashes: [String: [UInt64]] = [
    "80x24/1": [
      18_432_778_838_637_728_384, 16_771_858_011_004_455_232, 18_155_016_440_018_098_617,
      10_868_609_323_357_234_835, 11_422_834_343_140_897_428,
    ],
    "80x24/8": [
      15_600_828_957_982_821_321, 895_336_622_663_196_885, 519_056_696_605_806_950,
      5_438_887_340_066_769_151, 18_135_694_567_651_511_778,
    ],
    "80x24/32": [
      5_393_807_726_964_301_731, 8_056_399_385_024_889_820, 8_501_358_313_619_134_207,
      3_091_984_138_214_680_106, 7_460_398_659_276_797_233,
    ],
    "160x60/1": [
      3_496_137_776_737_532_382, 17_481_913_376_667_391_982, 1_659_966_886_872_990_663,
      6_702_277_322_755_427_231, 17_433_654_717_539_455_936,
    ],
    "160x60/8": [
      1_623_213_582_487_183_263, 18_398_837_373_904_821_482, 16_212_475_112_761_639_727,
      12_848_132_472_280_950_157, 16_469_380_528_327_117_572,
    ],
    "160x60/32": [
      8_864_155_170_856_759_187, 15_481_428_642_456_360_608, 5_038_879_306_653_250_336,
      14_852_783_797_071_797_462, 5_929_321_440_584_268_945,
    ],
  ]
}
