import SwiftTUIViews

/// The packing of values in a heat strip or calendar heatmap on true-color hosts.
public enum ChartHeatmapStyle: Sendable, Hashable {
  /// One background color per value.
  case cells
  /// Two values, top then bottom, per cell. An odd last value has an empty lower half.
  case halfBlocks
}

private enum HeatmapStyleKey: EnvironmentKey {
  static let defaultValue = ChartHeatmapStyle.cells
}

extension View {
  /// Sets the heat-map packing. Low-color hosts and color-independent accessibility
  /// modes always draw individual shade glyphs. ASCII hosts do not pack pairs.
  public func chartHeatmapStyle(_ style: ChartHeatmapStyle) -> some View {
    environment(\.chartHeatmapStyle, style)
  }
}

extension EnvironmentValues {
  fileprivate var chartHeatmapStyle: ChartHeatmapStyle {
    get { self[HeatmapStyleKey.self] }
    set { self[HeatmapStyleKey.self] = newValue }
  }

  var heatmapRendering: HeatmapRendering {
    let usesRamp = colorLevel == .trueColor && !chartUsesColorCues(accessibilityPreferences)
    return HeatmapRendering(
      palette: usesRamp ? ChartPalette(appearance: terminalAppearance, tint: tintStyle) : nil,
      paired: usesRamp && glyphTier >= .basic && chartHeatmapStyle == .halfBlocks)
  }
}

struct HeatmapRendering {
  let palette: ChartPalette?
  let paired: Bool
  var stride: Int { paired ? 2 : 1 }

  func color(_ intensity: Double?, tone: BannerTone) -> Color? {
    guard let palette, let intensity else { return nil }
    // Keep the zero bin distinct from a missing calendar day.
    return palette.appearance.backgroundColor.interpolated(
      to: palette.color(for: tone), progress: 0.08 + 0.92 * intensity)
  }

  @MainActor
  func cell(top: Color?, bottom: Color?, width: Int) -> some View {
    // ChartMarks already interpolates the intensity, keyed by date. A second
    // positional color transition would blend two different weeks on scroll.
    sample(top: top, bottom: bottom, width: width).transaction { $0.disablesAnimations = true }
  }

  @MainActor
  @ViewBuilder
  private func sample(top: Color?, bottom: Color?, width: Int) -> some View {
    if paired, let palette, let top {
      Text(String(repeating: "▀", count: width))
        .foregroundStyle(top).cellBackground(bottom ?? palette.appearance.backgroundColor)
    } else if paired, let bottom {
      Text(String(repeating: "▄", count: width)).foregroundStyle(bottom)
    } else if let top {
      Text(String(repeating: " ", count: width)).cellBackground(top)
    } else {
      Text(String(repeating: " ", count: width))
    }
  }
}
