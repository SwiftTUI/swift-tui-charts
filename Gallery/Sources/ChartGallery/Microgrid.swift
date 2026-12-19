import SwiftTUICharts

#if os(Linux)
  import FoundationEssentials
#else
  import Foundation
#endif

/// One entry in the log of an island microgrid: every number that the gallery charts for one
/// moment. A reading is one dataset of the gallery.
struct Reading: Sendable {
  /// A feeder and its load, as a percentage of its rating.
  struct Feeder: Sendable {
    let name: String
    let load: Double
  }

  /// A value that the operators steer towards a target, on a scale that ends at a limit.
  struct Goal: Sendable {
    let name: String
    let value: Double
    let target: Double
    let limit: Double
  }

  /// The date and the time of the reading, as the screen shows them.
  let moment: String

  /// The charge of the battery as a fraction, and the output of the two plants in kilowatts.
  let charge: Double
  let solar: Double
  let wind: Double

  let feeders: [Feeder]
  /// The output of each unit that is producing, in kilowatts.
  let units: [BarChartEntry]
  /// The energy of each of the last twelve hours, in kilowatt-hours.
  let hours: [BarChartEntry]
  /// The energy of each source today against the forecast, in kilowatt-hours.
  let sources: [ComparisonEntry]
  let goals: [Goal]
  /// The share of each source in the supply, in kilowatts.
  let mix: [BarChartEntry]

  /// Samples at intervals of half an hour. Their number differs between the readings.
  let windSpeed: [Double]
  let irradiance: [Double]
  let frequency: [Double]

  /// The demand and the solar output of the day, in blocks of two hours.
  let demandBlocks: [BarChartEntry]
  let solarBlocks: [BarChartEntry]

  /// The solar energy of each day of the log up to the reading, in kilowatt-hours.
  let yield: [DateValue]

  /// The energy that the island used and generated in a day, in kilowatt-hours: one point
  /// for each of the weeks before the reading. Their number differs between the readings.
  let used: [LineChartPoint]
  let generated: [LineChartPoint]
  /// The supply less the demand at each hour of the day, in kilowatts.
  let surplus: [LineChartPoint]
  /// The power that the battery was asked for and the power that it gave, in kilowatts. A
  /// point marks the hour at which the level changes.
  let plan: [LineChartPoint]
  let actual: [LineChartPoint]

  let events: [TimelineEntry]
  /// The sources that supply the island at the reading.
  let online: [LegendItem]
}

/// The data of the gallery: three readings from the log of an island microgrid.
///
/// Every value is written here or computed from the position of a sample with addition,
/// multiplication, division and rounding. Nothing is random and nothing reads a clock, so
/// each run draws the same charts on every platform.
enum Microgrid {
  /// The calendar of the log. It is fixed, so a day falls in the same cell everywhere.
  static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }()

  /// The bands of the feeder gauges, in percent of the rating of a feeder.
  static let limits = [
    ThresholdBand(upTo: 70, tone: .success), ThresholdBand(upTo: 90, tone: .warning),
    ThresholdBand(upTo: 120, tone: .critical),
  ]

  /// The key to the states of a feeder.
  static let states = [
    LegendItem("Normal", tone: .success), LegendItem("High", tone: .warning),
    LegendItem("Overload", tone: .critical), LegendItem("Offline"),
  ]

  static let readings = [dawn, noon, storm]

  /// A calm morning in March. The turbines carry the island and the sun is only just up.
  private static let dawn = Reading(
    moment: "14 Mar 06:00",
    charge: 0.34, solar: 0.6, wind: 5.4,
    feeders: [
      .init(name: "Harbour feeder", load: 38), .init(name: "Village feeder", load: 52),
      .init(name: "Desalination feeder", load: 24),
    ],
    units: [
      .init("Turbine 1", value: 2.9, tone: .info), .init("Turbine 2", value: 2.5, tone: .info),
      .init("Battery", value: 1.8, tone: .success),
      .init("Solar field", value: 0.4, tone: .warning),
      .init("Solar roof", value: 0.2, tone: .warning),
    ],
    hours: hourly(endingAt: 6, sun: 3, wind: 5, salt: 3),
    sources: [
      .init("Solar", current: 1, baseline: 2), .init("Wind", current: 31, baseline: 24),
      .init("Battery", current: 9, baseline: 12),
    ],
    goals: [
      .init(name: "Renewable share (%)", value: 74, target: 80, limit: 100),
      .init(name: "Yield today (kWh)", value: 41, target: 120, limit: 180),
      .init(name: "Reserve (hours)", value: 9, target: 8, limit: 24),
    ],
    mix: [
      .init("Wind", value: 5.4, tone: .info), .init("Battery", value: 1.8, tone: .success),
      .init("Solar", value: 0.6, tone: .warning),
    ],
    windSpeed: samples(30, base: 6, swing: 3, period: 14, salt: 5),
    irradiance: irradiance(30, endingAt: 6, peak: 480, salt: 11),
    frequency: samples(30, base: 49.9, swing: 0.1, period: 6, salt: 2),
    demandBlocks: blocks([4, 3, 3, 5, 7, 6, 6, 5, 6, 8, 7, 5], tone: .info),
    solarBlocks: blocks([0, 0, 0, 1, 3, 5, 6, 5, 3, 1, 0, 0], tone: .warning),
    yield: dailyYield(through: 68),
    used: weekly(9, endingOn: 68, salt: 3) { 124 - 30 * $0 },
    generated: weekly(9, endingOn: 68, salt: 7) { 40 + 150 * $0 },
    surplus: hours {
      1 + bump($0, at: 13, width: 5, height: 5) - bump($0, at: 19, width: 4, height: 5)
    },
    plan: steps([(0, 2), (7, 0), (10, -3), (16, 0), (18, 4), (22, 2), (24, 0)]),
    actual: steps([(0, 1), (6, -2), (9, -4), (17, -2), (19, 3), (21, 1), (23, -2)]),
    events: [
      .init("05:10  Night tariff ended", detail: "Battery held at 34 %", tone: .info),
      .init("05:48  Turbine 2 synchronised", detail: "2.5 kW to the harbour", tone: .success),
      .init("06:00  Dawn reading logged"),
    ],
    online: [
      .init("Wind", tone: .info), .init("Battery", tone: .success), .init("Solar", tone: .warning),
    ]
  )

  /// A clear noon in June. The sun carries the island and the battery is nearly full.
  private static let noon = Reading(
    moment: "21 Jun 13:00",
    charge: 0.82, solar: 10.8, wind: 1.9,
    feeders: [
      .init(name: "Harbour feeder", load: 64), .init(name: "Village feeder", load: 71),
      .init(name: "Desalination feeder", load: 88),
    ],
    units: [
      .init("Solar field", value: 5.4, tone: .warning),
      .init("Solar roof", value: 2.4, tone: .warning),
      .init("Canopy", value: 1.5, tone: .warning),
      .init("Quay array", value: 1.5, tone: .warning),
      .init("Turbine 1", value: 1.1, tone: .info), .init("Turbine 2", value: 0.8, tone: .info),
    ],
    hours: hourly(endingAt: 13, sun: 11, wind: 2, salt: 7),
    sources: [
      .init("Solar", current: 58, baseline: 52), .init("Wind", current: 14, baseline: 20),
      .init("Battery", current: 21, baseline: 21),
    ],
    goals: [
      .init(name: "Renewable share (%)", value: 96, target: 80, limit: 100),
      .init(name: "Yield today (kWh)", value: 93, target: 120, limit: 180),
      .init(name: "Reserve (hours)", value: 15, target: 8, limit: 24),
    ],
    mix: [.init("Solar", value: 10.8, tone: .warning), .init("Wind", value: 1.9, tone: .info)],
    windSpeed: samples(36, base: 2, swing: 2, period: 18, salt: 9),
    irradiance: irradiance(36, endingAt: 13, peak: 940, salt: 13),
    frequency: samples(36, base: 50, swing: 0.1, period: 9, salt: 6),
    demandBlocks: blocks([3, 3, 3, 4, 6, 8, 9, 9, 8, 7, 6, 4], tone: .info),
    solarBlocks: blocks([0, 0, 1, 4, 7, 10, 11, 10, 8, 5, 2, 0], tone: .warning),
    yield: dailyYield(through: 167),
    used: weekly(13, endingOn: 167, salt: 3) { 124 - 30 * $0 },
    generated: weekly(13, endingOn: 167, salt: 7) { 40 + 150 * $0 },
    surplus: hours {
      bump($0, at: 13, width: 7, height: 8) - 2 - bump($0, at: 20, width: 3, height: 3)
    },
    plan: steps([(0, 1), (6, 0), (9, -4), (17, 0), (19, 3), (24, 1)]),
    actual: steps([(0, 1), (6, 0), (9, -4), (15, -1), (17, 0), (19, 3), (23, 2), (24, 1)]),
    events: [
      .init("09:20  Canopy array online", detail: "Commissioned at 1.5 kW", tone: .success),
      .init("11:05  Battery above 80 %", detail: "Charging slowed", tone: .info),
      .init("12:40  Desalination at 88 % of rating", detail: "Watch the feeder", tone: .warning),
      .init("13:00  Noon reading logged"),
    ],
    online: [.init("Solar", tone: .warning), .init("Wind", tone: .info)]
  )

  /// A storm night in October. The turbines run hard, and the diesel set covers the peak.
  private static let storm = Reading(
    moment: "09 Oct 21:00",
    charge: 0.57, solar: 0, wind: 7.6,
    feeders: [
      .init(name: "Harbour feeder", load: 97), .init(name: "Village feeder", load: 84),
      .init(name: "Desalination feeder", load: 31),
    ],
    units: [
      .init("Turbine 1", value: 4.1, tone: .info), .init("Turbine 2", value: 3.5, tone: .info),
      .init("Battery", value: 3.1, tone: .success), .init("Diesel", value: 2.2, tone: .critical),
    ],
    hours: hourly(endingAt: 21, sun: 6, wind: 8, salt: 5),
    sources: [
      .init("Solar", current: 37, baseline: 44), .init("Wind", current: 96, baseline: 70),
      .init("Battery", current: 28, baseline: 18),
      .init("Diesel", current: 12, baseline: 0, tone: .critical),
    ],
    goals: [
      .init(name: "Renewable share (%)", value: 66, target: 80, limit: 100),
      .init(name: "Yield today (kWh)", value: 161, target: 120, limit: 180),
      .init(name: "Reserve (hours)", value: 6, target: 8, limit: 24),
    ],
    mix: [
      .init("Wind", value: 7.6, tone: .info), .init("Battery", value: 3.1, tone: .success),
      .init("Diesel", value: 2.2, tone: .critical),
    ],
    windSpeed: samples(48, base: 9, swing: 8, period: 30, salt: 3),
    irradiance: irradiance(48, endingAt: 21, peak: 520, salt: 17),
    frequency: samples(48, base: 49.7, swing: 0.4, period: 5, salt: 12),
    demandBlocks: blocks([4, 4, 3, 5, 6, 6, 7, 7, 8, 11, 12, 9], tone: .info),
    solarBlocks: blocks([0, 0, 0, 2, 4, 6, 5, 4, 2, 0, 0, 0], tone: .warning),
    yield: dailyYield(through: 277),
    used: weekly(17, endingOn: 277, salt: 3) { 124 - 30 * $0 },
    generated: weekly(17, endingOn: 277, salt: 7) { 40 + 150 * $0 },
    surplus: hours {
      2 + bump($0, at: 12, width: 4, height: 3) - bump($0, at: 20, width: 5, height: 8)
    },
    plan: steps([(0, 1), (7, 0), (11, -2), (15, 0), (17, 4), (24, 2)]),
    actual: steps([(0, 1), (7, 0), (11, -1), (14, 0), (17, 5), (20, 3), (22, 4), (24, 2)]),
    events: [
      .init("18:30  Gale warning received", detail: "Gusts to 17 m/s", tone: .warning),
      .init("19:12  Solar strings stowed", tone: .info),
      .init("20:05  Harbour feeder above 90 %", detail: "Load shedding armed", tone: .critical),
      .init("20:40  Diesel set started", detail: "2.2 kW for the evening peak", tone: .critical),
      .init("21:00  Storm reading logged"),
    ],
    online: [
      .init("Wind", tone: .info), .init("Battery", tone: .success),
      .init("Diesel", tone: .critical),
    ]
  )
}

// MARK: - Series

/// A repeatable value from 0 up to 1 for a position in a series. It stands in for noise: the
/// same position gives the same value on every run.
private func grain(_ index: Int, _ salt: Int) -> Double {
  Double((index * 73 + salt * 151) % 97) / 97
}

/// A rise from zero to one and a fall back to zero, once in every `period` positions.
private func wave(_ index: Int, period: Int) -> Double {
  1 - abs(Double(index % period) / Double(period) * 2 - 1)
}

/// A rise to `height` and a fall back to zero, centered on `center`.
private func bump(_ x: Double, at center: Double, width: Double, height: Double) -> Double {
  let distance = (x - center) / width
  return height * max(0, 1 - distance * distance)
}

private func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }

/// One point for each hour of a day, midnight to midnight.
private func hours(_ value: (Double) -> Double) -> [LineChartPoint] {
  (0...24).map { LineChartPoint(x: Double($0), y: rounded(value(Double($0)))) }
}

/// One point at each hour at which a level starts.
private func steps(_ levels: [(hour: Double, level: Double)]) -> [LineChartPoint] {
  levels.map { LineChartPoint(x: $0.hour, y: $0.level) }
}

/// `count` samples of a slow wave with noise on it.
private func samples(_ count: Int, base: Double, swing: Double, period: Int, salt: Int) -> [Double]
{
  (0..<count).map { index in
    rounded(base + swing * (0.7 * wave(index, period: period) + 0.3 * grain(index, salt)))
  }
}

/// `count` samples of the sunlight, half an hour apart, that end at `hour`.
private func irradiance(_ count: Int, endingAt hour: Int, peak: Double, salt: Int) -> [Double] {
  (0..<count).map { index in
    let time = Double(hour * 2 - (count - 1 - index) + 96).truncatingRemainder(dividingBy: 48) / 2
    let cloud = 0.6 + 0.4 * grain(index, salt)
    return (bump(time, at: 12.5, width: 6.5, height: peak) * cloud).rounded()
  }
}

/// The energy of the twelve hours that end at `hour`, each under the hour as its label.
private func hourly(endingAt hour: Int, sun: Double, wind: Double, salt: Int) -> [BarChartEntry] {
  (hour - 11...hour).map { offset in
    let hour = (offset + 24) % 24
    let solar = bump(Double(hour), at: 12.5, width: 6.5, height: sun)
    let gusts = 0.3 + 0.5 * wave(hour + salt, period: 9) + 0.2 * grain(hour, salt)
    return BarChartEntry(
      hour < 10 ? "0\(hour)" : "\(hour)", value: rounded(solar + wind * gusts),
      tone: solar > wind * gusts ? .warning : .info)
  }
}

/// Twelve blocks of two hours, each under the hour at which it starts.
private func blocks(_ values: [Double], tone: BannerTone) -> [BarChartEntry] {
  values.enumerated().map { index, value in
    BarChartEntry(index < 5 ? "0\(index * 2)" : "\(index * 2)", value: value, tone: tone)
  }
}

/// The first day of the log, Monday 5 January 2026, and the length of a day in seconds.
private let firstDay = Date(timeIntervalSinceReferenceDate: 9135 * 86_400)
private let dayLength = 86_400.0

/// How far the day at `index` is from midwinter, from 0 to 1. The longest day is 21 June.
private func season(_ index: Int) -> Double {
  max(0, 1 - abs(Double(index) - 167) / 183)
}

/// The solar energy of each day from the first day of the log through the day at `last`. The
/// days grow longer towards midsummer, the weather varies, and a few days yield nothing.
private func dailyYield(through last: Int) -> [DateValue] {
  (0...last).map { index in
    let weather = grain(index, 7)
    let value = weather < 0.05 ? 0 : ((0.25 + 0.75 * season(index)) * (0.35 + 0.65 * weather) * 70)
    return DateValue(firstDay.addingTimeInterval(Double(index) * dayLength), value: value.rounded())
  }
}

/// One point for each of the `count` weeks that end on the day at `last`. `value` gives the
/// level of a day from its season, and the weather of the week moves it a little.
private func weekly(
  _ count: Int, endingOn last: Int, salt: Int, _ value: (Double) -> Double
) -> [LineChartPoint] {
  (0..<count).map { week in
    let index = last - (count - 1 - week) * 7
    let weather = 0.92 + 0.1 * wave(index / 7 + salt, period: 5) + 0.06 * grain(index, salt)
    return LineChartPoint(
      date: firstDay.addingTimeInterval(Double(index) * dayLength),
      value: (value(season(index)) * weather).rounded())
  }
}
