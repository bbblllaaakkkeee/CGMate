//
//  AppointmentView.swift
//  CGMate
//
//  Appointment mode: pick the date of your last visit and get a one-page summary of what happened
//  since, to share with your care team. The optional written summary runs on your iPhone.
//

import SwiftUI

struct AppointmentView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("lastVisitTime") private var lastVisitTime: Double = 0
    @State private var narrative = ""
    @State private var busy = false
    @State private var message: String?

    private var since: Date {
        lastVisitTime > 0 ? Date(timeIntervalSince1970: lastVisitTime) : Calendar.current.date(byAdding: .day, value: -90, to: Date()) ?? Date()
    }

    private struct Period {
        var readings = 0
        var average = 0
        var tir = 0
        var cv = 0
        var lows = 0
        var highPercent = 0
        var lowPercent = 0
        var gmi = 0.0
    }

    private func period(_ entries: [GlucoseEntry]) -> Period? {
        guard entries.count >= 20 else { return nil }
        let values = entries.map { Double($0.sgv) }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0) { $0 + pow($1 - mean, 2) } / Double(values.count)
        let zones = entries.map { GlucoseZone.zone(for: $0.sgv) }
        let n = Double(entries.count)
        var p = Period()
        p.readings = entries.count
        p.average = Int(mean.rounded())
        p.tir = Int((Double(zones.filter { $0 == .inRange }.count) / n * 100).rounded())
        p.highPercent = Int((Double(zones.filter { $0 == .high }.count) / n * 100).rounded())
        p.lowPercent = Int((Double(zones.filter { $0 == .low }.count) / n * 100).rounded())
        p.cv = mean > 0 ? Int((variance.squareRoot() / mean * 100).rounded()) : 0
        p.lows = LowEpisodes.count(in: entries)
        p.gmi = 3.31 + 0.02392 * mean
        return p
    }

    private var summaryText: String {
        let now = Date()
        let days = max(1, Int(now.timeIntervalSince(since) / 86_400))
        let all = appModel.recentEntries
        let current = all.filter { $0.date >= since }
        let previous = all.filter { $0.date < since && $0.date >= since.addingTimeInterval(-Double(days) * 86_400) }
        var lines: [String] = []
        lines.append("CGMate appointment summary")
        lines.append("Since \(since.formatted(date: .abbreviated, time: .omitted)) (\(days) days). Target range \(GlucoseUnit.string(GlucoseThresholds.low))-\(GlucoseUnit.string(GlucoseThresholds.high)) \(GlucoseUnit.label).")

        let loadedDays = Int(now.timeIntervalSince(all.map(\.date).min() ?? now) / 86_400)
        if loadedDays + 1 < days {
            lines.append("Note: only about \(loadedDays) days of readings are loaded. Set the Statistics range to 90D and refresh for a full picture.")
        }

        if let c = period(current) {
            lines.append("")
            lines.append("Glucose")
            lines.append("- Time in range: \(c.tir)% (high \(c.highPercent)%, low \(c.lowPercent)%)")
            lines.append("- Average: \(GlucoseUnit.string(c.average)) \(GlucoseUnit.label), estimated A1C (GMI) \(String(format: "%.1f", c.gmi))%")
            lines.append("- Variability (CV): \(c.cv)%")
            lines.append("- Low episodes: \(c.lows)")
            if let p = period(previous) {
                let diff = c.tir - p.tir
                lines.append("- Compared with the previous \(days) days: time in range \(diff >= 0 ? "+" : "")\(diff) points (was \(p.tir)%), average \(GlucoseUnit.string(p.average)), lows \(p.lows)")
            }
        } else {
            lines.append("")
            lines.append("Not enough readings since that date to summarize.")
        }

        let changes = TherapyStore.loadChanges().filter { $0.date >= since }.sorted { $0.date < $1.date }
        lines.append("")
        if changes.isEmpty {
            lines.append("Therapy changes logged: none")
        } else {
            lines.append("Therapy changes logged")
            for change in changes {
                let outcome = CoachContext.outcome(for: change, entries: all)
                var text = "- \(change.date.formatted(date: .abbreviated, time: .omitted)): \(change.kind), \(change.detail)"
                if let before = outcome.before, let after = outcome.after {
                    text += ". Time in range \(before)% in the week before, \(after)% since"
                }
                lines.append(text)
            }
        }

        let events = TherapyStore.loadEvents().filter { $0.date >= since }
        if !events.isEmpty {
            let counts = Dictionary(grouping: events, by: \.kind).map { "\($0.key) \($0.value.count)" }.sorted()
            lines.append("Tagged events: \(counts.joined(separator: ", "))")
        }

        let meals = MealJournal.shared.entries.filter { $0.date >= since && $0.carbs >= 15 }
        let scored = meals.compactMap { entry in appModel.journalImpact(for: entry).map { (entry, $0) } }
        if scored.count >= 4,
           let gentle = scored.min(by: { $0.1.rise < $1.1.rise }),
           let spike = scored.max(by: { $0.1.rise < $1.1.rise }) {
            lines.append("")
            lines.append("Meals (\(scored.count) with readings)")
            lines.append("- Gentlest: \(gentle.0.name), \(GlucoseUnit.signed(gentle.1.rise)) \(GlucoseUnit.label)")
            lines.append("- Biggest rise: \(spike.0.name), \(GlucoseUnit.signed(spike.1.rise)) \(GlucoseUnit.label)")
        }

        if !narrative.isEmpty {
            lines.append("")
            lines.append("Written summary")
            lines.append(narrative)
        }
        lines.append("")
        lines.append("Generated by CGMate from CGM readings and logs. For discussion with a care team, not medical advice.")
        return lines.joined(separator: "\n")
    }

    var body: some View {
        Form {
            Section {
                DatePicker("Last visit", selection: Binding(
                    get: { since },
                    set: { lastVisitTime = $0.timeIntervalSince1970 }
                ), in: ...Date(), displayedComponents: .date)
            } footer: {
                Text("Summarizes everything since this date. CGMate keeps up to 90 days of readings, so set Statistics to 90D for long gaps.")
            }

            Section("Summary") {
                Text(summaryText)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
            }

            Section {
                Button {
                    Task { await writeSummary() }
                } label: {
                    HStack {
                        Label("Write a short summary with Apple Intelligence", systemImage: "sparkles")
                        if busy { Spacer(); ProgressView() }
                    }
                }
                .disabled(busy)
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                ShareLink(item: summaryText) { Label("Share Summary", systemImage: "square.and.arrow.up") }
            } footer: {
                Text("The written summary runs on your iPhone and adds questions you might raise at the visit.")
            }
        }
        .navigationTitle("Appointment")
        .navigationBarTitleDisplayMode(.inline)
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }

    private func writeSummary() async {
        guard OnDeviceAI.available else { message = OnDeviceAI.unavailableMessage; return }
        busy = true
        message = nil
        narrative = ""
        defer { busy = false }
        let facts = summaryText
        do {
            let text = try await appModel.respondUsingAppleIntelligence(
                instructions: "You prepare short notes for a diabetes clinic visit from CGM data. Use only the numbers given. Write 3 or 4 plain sentences on what changed since the last visit, then one line starting with 'Questions to ask:' that lists two or three questions for the care team. Never recommend insulin doses or therapy changes.",
                prompt: facts
            )
            narrative = text.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            message = "Couldn't write the summary: \(error.localizedDescription)"
        }
    }
}

// MARK: Settings for the insight features

struct SmartSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("weeklyInsightsOnDevice") private var weeklyOnDevice = true

    var body: some View {
        Form {
            Section {
                Toggle("Write weekly insights on this iPhone", isOn: $weeklyOnDevice)
            } header: {
                Text("Weekly insights")
            } footer: {
                Text("On: Apple Intelligence writes the weekly insights on your iPhone and nothing is sent to a third-party AI. It falls back to your chosen provider if Apple Intelligence isn't available. Off: your chosen provider writes them.")
            }
            Section {
                NavigationLink { AppointmentView() } label: { Label("Appointment Summary", systemImage: "stethoscope") }
            } header: {
                Text("Planning")
            }
            Section {
                Text("To add the meal prompt widget, press and hold the Lock Screen or Home Screen, tap Customize or the plus button, and choose Meal Prompt. It shows when a meal is due, using your Breakfast, Lunch and Dinner times from Alerts & Reminders, and opens your meals when tapped.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Insights & Planning")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }
}
