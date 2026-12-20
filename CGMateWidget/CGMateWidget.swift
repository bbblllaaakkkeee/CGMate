//
//  CGMateWidget.swift
//  CGMateWidget
//
//  Created by Blake K on 7/30/26.
//
import WidgetKit
import SwiftUI

struct GlucoseEntryData: TimelineEntry {
    let date: Date
    let glucose: Int
    let trend: String
    let readingDate: Date
    let colorIndex: Int
    var mmol: Bool = false
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> GlucoseEntryData {
        GlucoseEntryData(date: Date(), glucose: 120, trend: "→", readingDate: Date(), colorIndex: 0)
    }
    
    func getSnapshot(in context: Context, completion: @escaping (GlucoseEntryData) -> Void) {
        completion(loadEntry())
    }
    
    func getTimeline(in context: Context, completion: @escaping (Timeline<GlucoseEntryData>) -> Void) {
        let entry = loadEntry()
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 5, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
    
    func loadEntry() -> GlucoseEntryData {
        let defaults = UserDefaults(suiteName: "group.cgmate")
        let glucose = defaults?.integer(forKey: "widgetGlucose") ?? 0
        let trend = defaults?.string(forKey: "widgetTrend") ?? "→"
        let readingDate = defaults?.object(forKey: "widgetDate") as? Date ?? Date()
        let colorIndex = defaults?.integer(forKey: "widgetColorIndex") ?? 0
        return GlucoseEntryData(date: Date(), glucose: glucose, trend: trend, readingDate: readingDate, colorIndex: colorIndex, mmol: defaults?.bool(forKey: "widgetUnitMmol") ?? false)
    }
}

struct CGMateWidgetEntryView: View {
    var entry: GlucoseEntryData
    
    var themeColor: Color {
        let colors: [Color] = [.teal, .blue, .purple, .pink, .orange, .green]
        return colors[entry.colorIndex % colors.count]
    }
    
    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(entry.mmol ? String(format: "%.1f", Double(entry.glucose) / 18.0182) : "\(entry.glucose)")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Text(entry.trend)
                    .font(.system(size: 20, weight: .semibold))
            }
            Text(entry.mmol ? "mmol/L" : "mg/dL")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(entry.readingDate, style: .relative)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerBackground(themeColor.opacity(0.15), for: .widget)
    }
}

struct CGMateWidget: Widget {
    let kind: String = "CGMateWidget"
    
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            CGMateWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("CGMate")
        .description("Your latest glucose reading at a glance.")
        .supportedFamilies([.systemSmall])
        .disfavoredLocations([.carPlay], for: [.systemSmall])
    }
}
