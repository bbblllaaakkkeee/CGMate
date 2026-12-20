//
//  CGMateTIRWidget.swift
//  CGMateWidget
//
//  Home Screen and Lock Screen widget: time in range today, 7 days and lows. Tapping opens the Coach.
//

import WidgetKit
import SwiftUI

struct TIRWidgetEntry: TimelineEntry {
    let date: Date
    let today: Int
    let week: Int
    let goal: Int
    let lows: Int
}

struct TIRWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> TIRWidgetEntry {
        TIRWidgetEntry(date: Date(), today: 72, week: 68, goal: 70, lows: 1)
    }

    func getSnapshot(in context: Context, completion: @escaping (TIRWidgetEntry) -> Void) {
        completion(load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TIRWidgetEntry>) -> Void) {
        let next = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [load()], policy: .after(next)))
    }

    private func load() -> TIRWidgetEntry {
        let defaults = UserDefaults(suiteName: "group.CGMate") ?? UserDefaults(suiteName: "group.cgmate")
        let goal = defaults?.integer(forKey: "widgetGoal") ?? 0
        return TIRWidgetEntry(
            date: Date(),
            today: defaults?.integer(forKey: "widgetTIRToday") ?? 0,
            week: defaults?.integer(forKey: "widgetTIRWeek") ?? 0,
            goal: goal == 0 ? 70 : goal,
            lows: defaults?.integer(forKey: "widgetLows") ?? 0
        )
    }
}

private func ringColor(_ percent: Int, goal: Int) -> Color {
    if percent >= goal { return Color(red: 0.3, green: 0.85, blue: 0.55) }
    if percent >= goal - 20 { return .orange }
    return Color(red: 1.0, green: 0.3, blue: 0.35)
}

private struct WidgetRing: View {
    let percent: Int
    let goal: Int
    var lineWidth: CGFloat = 9

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(Double(percent) / 100, 1))
                .stroke(ringColor(percent, goal: goal), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

struct TIRWidgetView: View {
    var entry: TIRWidgetEntry
    @Environment(\.widgetFamily) private var family

    private let tint = Color(red: 0.40, green: 0.45, blue: 0.98)
    private let background = Color(red: 0.04, green: 0.05, blue: 0.1)

    private var lowsText: String {
        entry.lows == 0 ? "No lows" : (entry.lows == 1 ? "1 low" : "\(entry.lows) lows")
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                Gauge(value: Double(min(entry.today, 100)), in: 0...100) {
                    Text("TIR")
                } currentValueLabel: {
                    Text("\(entry.today)")
                }
                .gaugeStyle(.accessoryCircular)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text("Time in range").font(.caption.bold())
                    Text("Today \(entry.today)% \u{00B7} 7 days \(entry.week)%").font(.caption)
                    Text(lowsText).font(.caption2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .systemMedium:
                HStack(spacing: 18) {
                    ringBlock(percent: entry.today, label: "Today")
                    ringBlock(percent: entry.week, label: "7 days")
                    VStack(alignment: .leading, spacing: 6) {
                        Text(lowsText).font(.subheadline.weight(.semibold))
                        Text("Goal \(entry.goal)%").font(.caption).foregroundStyle(.white.opacity(0.7))
                        Spacer(minLength: 0)
                        Label("Ask Coach", systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(tint, in: Capsule())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(.white)
            default:
                VStack(spacing: 6) {
                    ZStack {
                        WidgetRing(percent: entry.today, goal: entry.goal)
                        VStack(spacing: 0) {
                            Text("\(entry.today)%").font(.title2.bold())
                            Text("today").font(.caption2).foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .frame(width: 84, height: 84)
                    Text("7 days \(entry.week)% \u{00B7} \(lowsText)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.8))
                }
                .foregroundStyle(.white)
            }
        }
        .widgetURL(URL(string: "cgmate://coach"))
        .containerBackground(for: .widget) {
            switch family {
            case .accessoryCircular, .accessoryRectangular:
                Color.clear
            default:
                background
            }
        }
    }

    private func ringBlock(percent: Int, label: String) -> some View {
        VStack(spacing: 4) {
            ZStack {
                WidgetRing(percent: percent, goal: entry.goal, lineWidth: 8)
                Text("\(percent)%").font(.subheadline.bold())
            }
            .frame(width: 66, height: 66)
            Text(label).font(.caption2).foregroundStyle(.white.opacity(0.7))
        }
    }
}

struct CGMateTIRWidget: Widget {
    let kind: String = "CGMateTIRWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TIRWidgetProvider()) { entry in
            TIRWidgetView(entry: entry)
        }
        .configurationDisplayName("Time in Range")
        .description("Today and 7-day time in range, plus lows. Tap to ask the coach.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        .disfavoredLocations([.carPlay], for: [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
