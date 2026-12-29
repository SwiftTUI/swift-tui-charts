import SwiftTUIViews

/// A compact textual timeline for ordered events or releases.
///
/// A single lane retains the original compact rail. To draw parallel work,
/// fork from one event and list the joining lanes at the merge.
///
/// ```swift
/// Timeline([
///   .init("Start", forks: [1]),
///   .init("Compile"),
///   .init("Lint", lane: 1),
///   .init("Package", merges: [1])
/// ])
/// ```
public struct Timeline: View {
  public var entries: [TimelineEntry]
  /// Optional explicit inks keyed by lane identifier. Other lanes cycle through status colors.
  public var laneColors: [Int: Color]
  @Environment(\.glyphTier) private var tier
  @Environment(\.accessibilityPreferences) private var preferences
  @Environment(\.terminalAppearance) private var appearance
  @Environment(\.tintStyle) private var tint

  public init(_ entries: [TimelineEntry], laneColors: [Int: Color] = [:]) {
    self.entries = entries
    self.laneColors = laneColors
  }

  public var body: some View {
    let lanes = Set(entries.flatMap { [$0.lane] + $0.forks + $0.merges }).sorted()
    let multiple = lanes.count > 1
    VStack(alignment: .leading, spacing: 0) {
      if multiple {
        let palette = ChartPalette(appearance: appearance, tint: tint)
        let tones: [BannerTone] = [.info, .success, .warning, .critical]
        let inks = lanes.enumerated().map { i, lane in
          laneColors[lane] ?? palette.color(for: tones[i % tones.count])
        }
        let rail = TimelineRail(
          entries: entries, lanes: lanes, colors: inks, tier: tier,
          cues: chartUsesColorCues(preferences))
        HStack(alignment: .top, spacing: 1) {
          Canvas(rail).frame(width: rail.width, height: rail.height)
          VStack(alignment: .leading, spacing: 0) {
            ForEach(entries.indices, id: \.self) { index in
              let entry = entries[index]
              Text(entry.title).lineLimit(1)
              ChartToneCue(tone: entry.tone)
              if let detail = entry.detail {
                Text(detail).foregroundStyle(.separator).lineLimit(1)
              }
              if entry.hasConnections {
                Text(" ")
              }
            }
          }
        }
      } else {
        ForEach(entries.indices, id: \.self) { index in
          timelineEntryView(entries[index], isLast: index == entries.count - 1)
        }
      }
    }.accessibilityRepresentation {
      ChartDataView(entries.map { $0.record(multiple: multiple) }, title: "Timeline data")
    }
  }
}

extension TimelineEntry {
  var hasConnections: Bool {
    forks.contains { $0 != lane } || merges.contains { $0 != lane }
  }

  func record(multiple: Bool) -> ChartDataRecord {
    var details = [detail, chartDataTone(tone)].compactMap { $0 }
    if multiple {
      details.append("Lane \(lane)")
      for id in forks where id != lane { details.append("Fork to lane \(id)") }
      for id in merges where id != lane { details.append("Merge from lane \(id)") }
    }
    return ChartDataRecord(title, detail: details.joined(separator: ", "))
  }
}
