//
//  GlucoseIntents.swift
//  CGMate
//
//  Siri and Shortcuts: ask for your glucose, time in range, streak, or log carbs by voice.
//

import AppIntents
import SwiftUI

enum SiriSettings {
    static var enabled: Bool { AlertDefaults.bool("siriGlucoseEnabled", true) }
    static var includeTrend: Bool { AlertDefaults.bool("siriIncludeTrend", true) }
    static var includeAge: Bool { AlertDefaults.bool("siriIncludeAge", true) }
    static var includeTIR: Bool { AlertDefaults.bool("siriIncludeTIR", false) }
    static var logCarbsEnabled: Bool { AlertDefaults.bool("siriLogCarbsEnabled", false) }
    static var confirmLogging: Bool { AlertDefaults.bool("siriConfirmLogging", true) }

    static var shared: UserDefaults? {
        let primary = UserDefaults(suiteName: "group.CGMate")
        if primary?.object(forKey: "widgetGlucose") != nil { return primary }
        return UserDefaults(suiteName: "group.cgmate") ?? primary
    }

    static func trendWords(_ arrow: String) -> String {
        switch arrow {
        case "⇈", "↑↑": return "rising fast"
        case "↑": return "rising"
        case "↗": return "rising slowly"
        case "→": return "steady"
        case "↘": return "falling slowly"
        case "↓": return "falling"
        case "⇊", "↓↓": return "falling fast"
        default: return ""
        }
    }

    static let disabledMessage = "Siri glucose answers are turned off in CGMate. You can turn them on in Options, Siri & Shortcuts."
}

struct GlucoseNowIntent: AppIntent {
    static let title: LocalizedStringResource = "What's My Glucose"
    static let description = IntentDescription("Hear your latest glucose reading from CGMate.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SiriSettings.enabled else { return .result(dialog: IntentDialog(stringLiteral: SiriSettings.disabledMessage)) }
        guard let defaults = SiriSettings.shared, defaults.integer(forKey: "widgetGlucose") > 0,
              let when = defaults.object(forKey: "widgetDate") as? Date else {
            return .result(dialog: "I don't have a reading yet. Open CGMate once so it can load your glucose.")
        }
        let mgdl = defaults.integer(forKey: "widgetGlucose")
        let useMmol = defaults.bool(forKey: "widgetUnitMmol")
        let value = useMmol ? String(format: "%.1f", Double(mgdl) / 18.0182) : "\(mgdl)"
        var sentence = "Your glucose is \(value)"
        if SiriSettings.includeTrend {
            let words = SiriSettings.trendWords(defaults.string(forKey: "widgetTrend") ?? "")
            if !words.isEmpty { sentence += " and \(words)" }
        }
        let minutes = max(0, Int(Date().timeIntervalSince(when) / 60))
        if SiriSettings.includeAge {
            sentence += minutes < 2 ? ", just now." : ", from \(minutes) minutes ago."
        } else {
            sentence += "."
        }
        if minutes >= 20 { sentence += " That reading is getting old, so open CGMate to refresh it." }
        if SiriSettings.includeTIR {
            sentence += " You're \(defaults.integer(forKey: "widgetTIRToday")) percent in range today."
        }
        return .result(dialog: IntentDialog(stringLiteral: sentence))
    }
}

struct TimeInRangeIntent: AppIntent {
    static let title: LocalizedStringResource = "My Time in Range"
    static let description = IntentDescription("Hear today's and this week's time in range.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SiriSettings.enabled else { return .result(dialog: IntentDialog(stringLiteral: SiriSettings.disabledMessage)) }
        guard let defaults = SiriSettings.shared, defaults.object(forKey: "widgetTIRToday") != nil else {
            return .result(dialog: "I don't have data yet. Open CGMate once so it can load your glucose.")
        }
        let today = defaults.integer(forKey: "widgetTIRToday")
        let week = defaults.integer(forKey: "widgetTIRWeek")
        let lows = defaults.integer(forKey: "widgetLows")
        let goal = defaults.integer(forKey: "widgetGoal")
        var sentence = "You're \(today) percent in range today and \(week) percent over the last 7 days."
        if lows > 0 { sentence += " You've had \(lows) low\(lows == 1 ? "" : "s") today." }
        if goal > 0 { sentence += today >= goal ? " That meets your goal." : " Your goal is \(goal) percent." }
        return .result(dialog: IntentDialog(stringLiteral: sentence))
    }
}

struct StreakIntent: AppIntent {
    static let title: LocalizedStringResource = "My Streak"
    static let description = IntentDescription("Hear your current daily goal streak.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SiriSettings.enabled else { return .result(dialog: IntentDialog(stringLiteral: SiriSettings.disabledMessage)) }
        let kinds = GoalStore.enabledKinds
        guard !kinds.isEmpty else { return .result(dialog: "You haven't turned on any daily goals yet. You can do that in Options, Daily Goals.") }
        let overall = GoalStore.overallStreak
        let sentence = overall == 0
            ? "Your streak is at zero. Meet today's goal to start one."
            : "You're on a \(overall) day streak."
        return .result(dialog: IntentDialog(stringLiteral: sentence))
    }
}

struct LogCarbsIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Carbs"
    static let description = IntentDescription("Log carbs to Nightscout without opening CGMate.")
    static let openAppWhenRun = false

    @Parameter(title: "Carbs (grams)", requestValueDialog: "How many grams of carbs?")
    var carbs: Int

    static var parameterSummary: some ParameterSummary { Summary("Log \(\.$carbs) grams of carbs") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SiriSettings.logCarbsEnabled else {
            return .result(dialog: "Logging carbs by Siri is off. You can turn it on in Options, Siri & Shortcuts.")
        }
        guard (1...300).contains(carbs) else {
            return .result(dialog: "That doesn't look right. I can log between 1 and 300 grams.")
        }
        let url = UserDefaults.standard.string(forKey: "nightscoutURL") ?? ""
        let secret = KeychainStore.load("nightscoutSecret")
        guard !url.isEmpty else {
            return .result(dialog: "Logging by Siri needs a Nightscout connection. Open CGMate to set one up.")
        }
        if SiriSettings.confirmLogging {
            try await requestConfirmation(result: .result(dialog: IntentDialog(stringLiteral: "Log \(carbs) grams of carbs?")))
        }
        do {
            let client = NightscoutClient(baseURL: url, apiSecret: secret)
            try await client.logTreatment(carbs: Double(carbs), insulin: nil, notes: "Logged by Siri")
            return .result(dialog: IntentDialog(stringLiteral: "Logged \(carbs) grams of carbs."))
        } catch {
            return .result(dialog: "I couldn't reach Nightscout, so nothing was logged. Try again or log it in CGMate.")
        }
    }
}

struct SiriSettingsView: View {
    @AppStorage("siriGlucoseEnabled") private var enabled = true
    @AppStorage("siriIncludeTrend") private var trend = true
    @AppStorage("siriIncludeAge") private var age = true
    @AppStorage("siriIncludeTIR") private var tir = false
    @AppStorage("siriLogCarbsEnabled") private var logCarbs = false
    @AppStorage("siriConfirmLogging") private var confirm = true

    var body: some View {
        Form {
            Section {
                Toggle("Answer glucose questions", isOn: $enabled)
                if enabled {
                    Toggle("Say the trend", isOn: $trend)
                    Toggle("Say how old the reading is", isOn: $age)
                    Toggle("Add today's time in range", isOn: $tir)
                }
            } header: {
                Text("Ask Siri")
            } footer: {
                Text("Try \"What's my glucose in CGMate\", \"My time in range in CGMate\" or \"My streak in CGMate\". Siri can answer from the lock screen, so turn this off if you don't want your glucose spoken aloud.")
            }
            Section {
                Toggle("Log carbs by voice", isOn: $logCarbs)
                if logCarbs {
                    Toggle("Ask me to confirm first", isOn: $confirm)
                }
            } header: {
                Text("Logging")
            } footer: {
                Text("Say \"Log carbs in CGMate\". This sends the carbs straight to Nightscout using your saved address and secret. It never logs insulin.")
            }
            Section {
                Text("All CGMate shortcuts also appear in the Shortcuts app, where you can add them to the Action button, Control Center or your Lock Screen.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Siri & Shortcuts")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }
}
