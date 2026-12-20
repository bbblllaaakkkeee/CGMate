//
//  JournalInsights.swift
//  CGMate
//
//  Time-of-day insight, compare-to-last-time, the plain meal result format and the weekly digest text.
//

import SwiftUI
import Charts

private func displayValue(_ mgdl: Double) -> Double {
    GlucoseUnit.isMmol ? mgdl / 18.0182 : mgdl
}

private func signedValue(_ mgdl: Double) -> String {
    GlucoseUnit.isMmol ? String(format: "%+.1f", mgdl / 18.0182) : String(format: "%+.0f", mgdl)
}

enum MealPeriod: String {
    case breakfast = "Breakfast"
    case lunch = "Lunch"
    case dinner = "Dinner"
    case late = "Snacks and late meals"

    static func of(_ date: Date) -> MealPeriod {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<11: return .breakfast
        case 11..<16: return .lunch
        case 16..<21: return .dinner
        default: return .late
        }
    }
}

enum JournalInsights {
    static func bestTime(_ rows: [(entry: JournalEntry, impact: MealImpact?)]) -> String? {
        var groups: [MealPeriod: [Double]] = [:]
        for row in rows {
            guard let impact = row.impact, row.entry.carbs >= 15 else { continue }
            groups[MealPeriod.of(row.entry.date), default: []].append(Double(impact.rise) / row.entry.carbs * 10)
        }
        let averages = groups.filter { $0.value.count >= 2 }.mapValues { $0.reduce(0, +) / Double($0.count) }
        guard averages.count >= 2,
              let best = averages.min(by: { $0.value < $1.value }),
              let worst = averages.max(by: { $0.value < $1.value }) else { return nil }
        return "Per 10 g of carbs, your rise is lowest at \(best.key.rawValue.lowercased()) (\(signedValue(best.value)) \(GlucoseUnit.label)) and highest at \(worst.key.rawValue.lowercased()) (\(signedValue(worst.value)))."
    }
}

extension MealJournal {
    // The most recent earlier journal meal with the same name.
    func previous(for entry: JournalEntry) -> JournalEntry? {
        let key = entry.name.trimmingCharacters(in: .whitespaces).lowercased()
        return entries.first {
            $0.id != entry.id && $0.date < entry.date && $0.name.trimmingCharacters(in: .whitespaces).lowercased() == key
        }
    }
}

// MARK: Compare to last time

struct CompareToLast: View {
    @Environment(AppModel.self) private var appModel
    let entry: JournalEntry
    let current: MealImpact

    var body: some View {
        if let previous = MealJournal.shared.previous(for: entry), let old = appModel.journalImpact(for: previous) {
            DisclosureGroup {
                Chart {
                    ForEach(old.points) { point in
                        LineMark(x: .value("Minutes", point.minutes), y: .value("Glucose", displayValue(Double(point.sgv))), series: .value("Meal", "Last time"))
                            .foregroundStyle(by: .value("Meal", "Last time"))
                    }
                    ForEach(current.points) { point in
                        LineMark(x: .value("Minutes", point.minutes), y: .value("Glucose", displayValue(Double(point.sgv))), series: .value("Meal", "This time"))
                            .foregroundStyle(by: .value("Meal", "This time"))
                    }
                }
                .chartForegroundStyleScale(["This time": Color.accentColor, "Last time": Color.gray])
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 140)

                Text("This time: peak \(GlucoseUnit.string(current.peak)) at \(current.minutesToPeak) min, rise \(GlucoseUnit.signed(current.rise)).")
                    .font(.caption2)
                Text("\(previous.date.formatted(.dateTime.month(.abbreviated).day())): peak \(GlucoseUnit.string(old.peak)) at \(old.minutesToPeak) min, rise \(GlucoseUnit.signed(old.rise)).")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } label: {
                Label("Compare to last time", systemImage: "arrow.left.arrow.right")
                    .font(.caption.weight(.semibold))
            }
        }
    }
}

// MARK: Plain meal result

struct MealPlainSummary: View {
    let items: [MealItem]
    @AppStorage("mealSummaryExtras") private var extras = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 3) {
                    line("Item identified:", item.foodName)
                    line("Serving Size:", item.portionGrams > 0 ? "\(Int(item.portionGrams.rounded())) g" : "Not estimated")
                    line("Carbs:", "\(grams(item.carbs))")
                    if extras {
                        line("Fiber:", grams(item.fiber))
                        line("Protein:", grams(item.protein))
                        line("Fat:", grams(item.fat))
                    }
                }
            }
            if items.count > 1 {
                Divider()
                line("Total carbs:", grams(items.reduce(0) { $0 + $1.carbs }))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func grams(_ value: Double) -> String {
        value.rounded() == value ? "\(Int(value)) g" : String(format: "%.1f g", value)
    }

    private func line(_ label: String, _ value: String) -> some View {
        (Text(label).fontWeight(.semibold) + Text(" " + value))
            .font(.subheadline)
    }
}

struct MealResultSettingsView: View {
    @AppStorage("mealSummaryExtras") private var extras = false

    var body: some View {
        Form {
            Section {
                Toggle("Show fiber, protein and fat", isOn: $extras)
            } footer: {
                Text("Photo results show the item identified, its serving size and its carbs. Turn this on to add fiber, protein and fat under each item. Tap Edit on a result to change any value.")
            }
            Section("Example") {
                MealPlainSummary(items: [MealItem(foodName: "Oatmeal with banana", portionGrams: 250, carbs: 48, protein: 9, fat: 6, fiber: 7)])
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Meal Result Format")
    }
}

// MARK: Weekly digest text

enum WeeklyDigest {
    @MainActor
    static func body() -> String? {
        guard let model = BackgroundRefresh.model else { return nil }
        let since = Date().addingTimeInterval(-7 * 86_400)
        let week = model.recentEntries.filter { $0.date >= since }.sorted { $0.date < $1.date }
        guard week.count > 100 else { return nil }

        let inRange = week.filter { GlucoseZone.zone(for: $0.sgv) == .inRange }.count
        let percent = Int((Double(inRange) / Double(week.count) * 100).rounded())

        var lows = 0
        var inLow = false
        for entry in week {
            let isLow = GlucoseZone.zone(for: entry.sgv) == .low
            if isLow && !inLow { lows += 1 }
            inLow = isLow
        }

        var text = "\(percent)% in range, \(lows) low\(lows == 1 ? "" : "s")."
        let meals = MealJournal.shared.entries
            .filter { $0.date >= since }
            .compactMap { entry in model.journalImpact(for: entry).map { (entry, $0) } }
        if meals.count >= 2,
           let best = meals.min(by: { $0.1.rise < $1.1.rise }),
           let worst = meals.max(by: { $0.1.rise < $1.1.rise }),
           best.0.id != worst.0.id {
            text += " Gentlest meal: \(best.0.name) (\(GlucoseUnit.signed(best.1.rise))). Biggest spike: \(worst.0.name) (\(GlucoseUnit.signed(worst.1.rise)))."
        }
        return text
    }
}
