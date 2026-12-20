//
//  CGMateStandByWidget.swift
//  CGMateWidget
//
//  A big, high-contrast glucose widget made for StandBy, the Lock Screen's partner on a charger.
//  Appearance comes from Options, StandBy & Widgets.
//

import WidgetKit
import SwiftUI
import Charts

struct StandByEntry: TimelineEntry {
    let date: Date
    let glucose: Int
    let trend: String
    let readingDate: Date
    let mmol: Bool
    let low: Int
    let high: Int
    let lowHex: String
    let midHex: String
    let highHex: String
    let tir: Int
    let background: String
    let showChart: Bool
    let showTIR: Bool
    let showAge: Bool
    let showArrow: Bool
    let series: [(t: Double, v: Double)]

    static var placeholder: StandByEntry {
        StandByEntry(date: Date(), glucose: 118, trend: "→", readingDate: Date(), mmol: false, low: 70, high: 180,
                     lowHex: "#FF5A5F", midHex: "#34D399", highHex: "#FBBF24", tir: 82, background: "black",
                     showChart: true, showTIR: true, showAge: true, showArrow: true,
                     series: (0..<30).map { (Date().timeIntervalSince1970 - Double(30 - $0) * 300, 110 + 25 * sin(Double($0) / 4)) })
    }
}

private func standByDefaults() -> UserDefaults? {
    let primary = UserDefaults(suiteName: "group.CGMate")
    if primary?.object(forKey: "widgetGlucose") != nil { return primary }
    return UserDefaults(suiteName: "group.cgmate") ?? primary
}

private func hexColor(_ hex: String, fallback: Color) -> Color {
    var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasPrefix("#") { s.removeFirst() }
    guard s.count == 6, let v = UInt32(s, radix: 16) else { return fallback }
    return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

struct StandByProvider: TimelineProvider {
    func placeholder(in context: Context) -> StandByEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (StandByEntry) -> Void) {
        completion(context.isPreview ? .placeholder : load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StandByEntry>) -> Void) {
        let entry = load()
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(5 * 60))))
    }

    private func load() -> StandByEntry {
        let d = standByDefaults()
        let flat = d?.array(forKey: "widgetSeries") as? [Double] ?? []
        var series: [(t: Double, v: Double)] = []
        var i = 0
        while i + 1 < flat.count { series.append((flat[i], flat[i + 1])); i += 2 }
        func flag(_ key: String, _ fallback: Bool) -> Bool { d?.object(forKey: key) as? Bool ?? fallback }
        return StandByEntry(
            date: Date(),
            glucose: d?.integer(forKey: "widgetGlucose") ?? 0,
            trend: d?.string(forKey: "widgetTrend") ?? "→",
            readingDate: d?.object(forKey: "widgetDate") as? Date ?? Date(),
            mmol: d?.bool(forKey: "widgetUnitMmol") ?? false,
            low: d?.object(forKey: "widgetLow") as? Int ?? 70,
            high: d?.object(forKey: "widgetHigh") as? Int ?? 180,
            lowHex: d?.string(forKey: "widgetHexLow") ?? "",
            midHex: d?.string(forKey: "widgetHexMid") ?? "",
            highHex: d?.string(forKey: "widgetHexHigh") ?? "",
            tir: d?.integer(forKey: "widgetTIRToday") ?? 0,
            background: d?.string(forKey: "sbBackground") ?? "black",
            showChart: flag("sbShowChart", true),
            showTIR: flag("sbShowTIR", true),
            showAge: flag("sbShowAge", true),
            showArrow: flag("sbShowArrow", true),
            series: series
        )
    }
}

struct StandByView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: StandByEntry

    private var zoneColor: Color {
        if entry.glucose < entry.low { return hexColor(entry.lowHex, fallback: .red) }
        if entry.glucose > entry.high { return hexColor(entry.highHex, fallback: .yellow) }
        return hexColor(entry.midHex, fallback: .green)
    }

    private var minutes: Int { max(0, Int(entry.date.timeIntervalSince(entry.readingDate) / 60)) }
    private var stale: Bool { minutes >= 20 }

    private var valueText: String {
        if entry.glucose <= 0 || stale { return "--" }
        return entry.mmol ? String(format: "%.1f", Double(entry.glucose) / 18.0182) : "\(entry.glucose)"
    }

    var body: some View {
        let accent = stale ? Color.gray : zoneColor
        Group {
            if family == .systemMedium {
                HStack(spacing: 12) {
                    reading(accent: accent)
                    if entry.showChart { chart(accent: accent).frame(maxWidth: .infinity) }
                }
            } else {
                VStack(spacing: 2) {
                    reading(accent: accent)
                    if entry.showChart { chart(accent: accent).frame(height: 36) }
                }
            }
        }
        .padding(family == .systemSmall ? 2 : 6)
        .containerBackground(for: .widget) { background(accent: accent) }
    }

    private func reading(accent: Color) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(valueText)
                    .font(.system(size: family == .systemSmall ? 58 : 72, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(accent)
                    .widgetAccentable()
                if entry.showArrow && !stale {
                    Text(entry.trend).font(.system(size: 26, weight: .bold)).foregroundStyle(accent)
                }
            }
            Text(entry.mmol ? "mmol/L" : "mg/dL").font(.caption2).foregroundStyle(.secondary)
            if entry.showAge {
                Text(minutes < 1 ? "now" : "\(minutes) min ago").font(.caption2).foregroundStyle(stale ? .orange : .secondary)
            }
            if entry.showTIR {
                Text("\(entry.tir)% in range").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func chart(accent: Color) -> some View {
        let points = entry.series.filter { $0.t > entry.date.timeIntervalSince1970 - 3 * 3600 }
        if points.count > 3 {
            Chart {
                RuleMark(y: .value("Low", entry.low)).foregroundStyle(.secondary.opacity(0.35))
                RuleMark(y: .value("High", entry.high)).foregroundStyle(.secondary.opacity(0.35))
                ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                    LineMark(x: .value("Time", Date(timeIntervalSince1970: p.t)), y: .value("Glucose", p.v))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(accent)
                }
            }
            .chartYScale(domain: min(40, Int(points.map(\.v).min() ?? 60) - 10)...max(250, Int(points.map(\.v).max() ?? 200) + 10))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
        }
    }

    @ViewBuilder
    private func background(accent: Color) -> some View {
        switch entry.background {
        case "clear": Color.clear
        case "zone": accent.opacity(0.22)
        default: Color.black
        }
    }
}

struct CGMateStandByWidget: Widget {
    let kind = "CGMateStandBy"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StandByProvider()) { entry in
            StandByView(entry: entry)
        }
        .configurationDisplayName("Glucose for StandBy")
        .description("A big, easy-to-read glucose number with a trend line. Works on the Home Screen and in StandBy.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .disfavoredLocations([.carPlay], for: [.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}
