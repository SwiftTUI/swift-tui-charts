import SwiftTUIViews

/// Resolve the data inks once for a plot. Two samples sharing a cell must
/// keep their own colors. Semantic text contrast would otherwise adjust the
/// first sample to make it readable on top of the second one.
struct ChartPalette {
  let appearance: TerminalAppearance
  let tint: AnyShapeStyle?
  let theme: Theme

  init(appearance: TerminalAppearance, tint: AnyShapeStyle?) {
    self.appearance = appearance
    self.tint = tint
    self.theme = appearance.synthesizedTheme()
  }

  func color(for tone: BannerTone) -> Color {
    let style = tone == .automatic ? tint ?? AnyShapeStyle(.tint) : metricAccentStyle(for: tone)
    return (try? resolveStyleColorResult(style: style, theme: theme, appearance: appearance).get())
      ?? appearance.tintColor
  }
}
