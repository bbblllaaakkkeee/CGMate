//
//  GlucoseComplication.swift
//  CGMateWatchWidget
//

import WidgetKit
import SwiftUI
import Charts
import AppIntents

struct ComplicationEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchSnapshot
}

struct GlucoseProvider: TimelineProvider {
    func placeholder(in context: Context) -> ComplicationEntry {
        ComplicationEntry(date: Date(), snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (ComplicationEntry) -> Void) {
        let snapshot = context.isPreview ? WatchSnapshot.sample : WatchSnapshot.load()
        completion(ComplicationEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ComplicationEntry>) -> Void) {
        Task {
            var snapshot = WatchSnapshot.load()
            if snapshot.directRefresh, !snapshot.nsURL.isEmpty,
               let readings = await WatchNightscout.fetch(url: snapshot.nsURL, secret: snapshot.nsSecret, hours: 12),
               !readings.isEmpty {
                snapshot.readings = readings
                snapshot.updated = Date().timeIntervalSince1970
                snapshot.save()
            }
            let now = Date()
            let entries = (0..<6).map { ComplicationEntry(date: now.addingTimeInterval(Double($0) * 60), snapshot: snapshot) }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(5 * 60))))
        }
    }
}

struct GlucoseComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ComplicationEntry

    private var snapshot: WatchSnapshot { entry.snapshot }
    private var stale: Bool { snapshot.isStale(at: entry.date) }
    private var minutes: Int { snapshot.ageMinutes(at: entry.date) ?? 0 }

    var body: some View {
        if let latest = snapshot.latest {
            let tint = stale ? Color.gray : snapshot.color(for: latest.v)
            let valueText = stale ? "--" : snapshot.fmt(latest.v)
            switch family {
            case .accessoryCircular:
                Gauge(value: Double(min(max(latest.v, 40), 300)), in: 40...300) {
                    EmptyView()
                } currentValueLabel: {
                    VStack(spacing: 0) {
                        Text(valueText).font(.system(.body, design: .rounded).bold())
                        if snapshot.showArrow, !stale, let arrow = snapshot.arrowSymbol {
                            Image(systemName: arrow).font(.system(size: 9, weight: .bold))
                        }
                    }
                }
                .gaugeStyle(.accessoryCircular)
                .tint(tint)
            case .accessoryRectangular:
                rectangular(latest: latest, tint: tint, valueText: valueText)
            case .accessoryInline:
                Text("\(valueText) \(snapshot.showArrow && !stale ? snapshot.arrowText : "") \(minutes)m")
            case .accessoryCorner:
                Text(valueText)
                    .font(.system(.title3, design: .rounded).bold())
                    .foregroundStyle(tint)
                    .widgetLabel {
                        Text("\(snapshot.showArrow && !stale ? snapshot.arrowText : "") \(minutes)m")
                    }
            default:
                Text(valueText)
            }
        } else {
            Text("Open CGMate")
        }
    }

    private func rectangular(latest: WatchReading, tint: Color, valueText: String) -> some View {
        let points = snapshot.recent(hours: snapshot.chartHours, at: entry.date)
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Text(valueText)
                        .font(.system(.title2, design: .rounded).bold())
                        .foregroundStyle(tint)
                    if snapshot.showArrow, !stale, let arrow = snapshot.arrowSymbol {
                        Image(systemName: arrow).font(.caption.bold())
                    }
                }
                HStack(spacing: 4) {
                    Text("\(minutes) min ago").font(.caption2)
                    if snapshot.tapRefresh != false {
                        Button(intent: RefreshGlucoseIntent()) {
                            Image(systemName: "arrow.clockwise").font(.caption2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("In range \(snapshot.tirToday)%").font(.caption2).foregroundStyle(.secondary)
            }
            Chart {
                RuleMark(y: .value("Low", snapshot.low)).foregroundStyle(.secondary.opacity(0.5))
                RuleMark(y: .value("High", snapshot.high)).foregroundStyle(.secondary.opacity(0.5))
                ForEach(points, id: \.t) { point in
                    LineMark(
                        x: .value("Time", Date(timeIntervalSince1970: point.t)),
                        y: .value("Glucose", point.v)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(tint)
                }
            }
            .chartYScale(domain: snapshot.yDomain(for: points))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
        }
    }
}

struct CGMateGlucoseComplication: Widget {
    let kind = "CGMateGlucose"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GlucoseProvider()) { entry in
            GlucoseComplicationView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Glucose")
        .description("Your latest reading, trend and time in range.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

@main
struct CGMateWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        CGMateGlucoseComplication()
    }
}


struct RefreshGlucoseIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Glucose"
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
        var snapshot = WatchSnapshot.load()
        if !snapshot.nsURL.isEmpty,
           let readings = await WatchNightscout.fetch(url: snapshot.nsURL, secret: snapshot.nsSecret, hours: 12),
           !readings.isEmpty {
            snapshot.readings = readings
            snapshot.updated = Date().timeIntervalSince1970
            snapshot.save()
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
