//
//  CGMateMealPromptWidget.swift
//  CGMateWidget
//
//  Lock Screen and Home Screen widget that nudges you to log a meal when one looks due.
//  Tap it to open your meals.
//

import WidgetKit
import SwiftUI

struct MealPromptEntry: TimelineEntry {
    let date: Date
    let dueName: String?
    let nextName: String
    let nextTime: Date
}

struct MealPromptProvider: TimelineProvider {
    private static let names = ["Breakfast", "Lunch", "Dinner"]
    private static let fallback = [8 * 60, 12 * 60 + 30, 18 * 60 + 30]

    private func slots() -> [Int] {
        let shared = UserDefaults(suiteName: "group.CGMate")
        let saved = shared?.array(forKey: "widgetMealSlots") as? [Int]
        return (saved?.count == 3 ? saved : nil) ?? Self.fallback
    }

    private func lastMeal() -> Date {
        UserDefaults(suiteName: "group.CGMate")?.object(forKey: "widgetLastMeal") as? Date ?? .distantPast
    }

    private func entry(at now: Date) -> MealPromptEntry {
        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        let minutes = slots()
        let last = lastMeal()
        var due: String?
        for (i, m) in minutes.enumerated() {
            let slot = start.addingTimeInterval(Double(m) * 60)
            // Due from the usual time until 3 hours later, unless something was already logged near it.
            if now >= slot, now < slot.addingTimeInterval(3 * 3600), last < slot.addingTimeInterval(-90 * 60) {
                due = Self.names[i]
            }
        }
        var next = (Self.names[0], start.addingTimeInterval(24 * 3600 + Double(minutes[0]) * 60))
        for (i, m) in minutes.enumerated() {
            let slot = start.addingTimeInterval(Double(m) * 60)
            if slot > now { next = (Self.names[i], slot); break }
        }
        return MealPromptEntry(date: now, dueName: due, nextName: next.0, nextTime: next.1)
    }

    func placeholder(in context: Context) -> MealPromptEntry {
        MealPromptEntry(date: Date(), dueName: "Lunch", nextName: "Dinner", nextTime: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (MealPromptEntry) -> Void) {
        completion(entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MealPromptEntry>) -> Void) {
        let now = Date()
        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        var times: [Date] = [now]
        for day in 0...1 {
            for m in slots() {
                let slot = start.addingTimeInterval(Double(day) * 86_400 + Double(m) * 60)
                times.append(slot)
                times.append(slot.addingTimeInterval(3 * 3600))
            }
        }
        let future = Set(times.filter { $0 >= now }).sorted()
        completion(Timeline(entries: future.map { entry(at: $0) }, policy: .atEnd))
    }
}

struct MealPromptView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MealPromptEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: entry.dueName == nil ? "fork.knife" : "fork.knife.circle.fill")
                        .font(.title3.weight(.semibold))
                    if entry.dueName != nil { Text("Log").font(.system(size: 10, weight: .bold)) }
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                if let due = entry.dueName {
                    Label("Log \(due.lowercased())?", systemImage: "fork.knife").font(.headline)
                    Text("Tap to log in one tap").font(.caption)
                } else {
                    Label("Meals", systemImage: "fork.knife").font(.headline)
                    Text("Next: \(entry.nextName) \(entry.nextTime.formatted(date: .omitted, time: .shortened))").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "fork.knife.circle.fill").font(.title).foregroundStyle(.tint)
                if let due = entry.dueName {
                    Text("Log your \(due.lowercased())?").font(.headline)
                    Text("Tap to open your meals").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Meals").font(.headline)
                    Text("Next: \(entry.nextName) around \(entry.nextTime.formatted(date: .omitted, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct CGMateMealPromptWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CGMateMealPromptWidget", provider: MealPromptProvider()) { entry in
            MealPromptView(entry: entry)
                .widgetURL(URL(string: "cgmate://meal"))
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Meal Prompt")
        .description("Reminds you to log a meal when one looks due. Tap to open your meals.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
        .disfavoredLocations([.carPlay], for: [.accessoryCircular, .accessoryRectangular, .systemSmall])
    }
}
