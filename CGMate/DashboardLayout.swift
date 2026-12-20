//
//  DashboardLayout.swift
//  CGMate
//
//  Lets you reorder and hide the cards on the Home screen.
//

import SwiftUI

enum HomeCardID: String, CaseIterable, Identifiable {
    case ring, summary, tirGoal, goals, quick, stats, conversation

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ring: return "Glucose Ring"
        case .summary: return "Yesterday Summary"
        case .tirGoal: return "Time in Range Rings"
        case .goals: return "Daily Goals & Streaks"
        case .quick: return "Quick Actions"
        case .stats: return "Range & Stat Cards"
        case .conversation: return "Start a Conversation"
        }
    }

    var icon: String {
        switch self {
        case .ring: return "circle.dashed"
        case .summary: return "sparkles"
        case .tirGoal: return "target"
        case .goals: return "flame"
        case .quick: return "square.grid.2x2"
        case .stats: return "chart.bar"
        case .conversation: return "bubble.left.and.bubble.right"
        }
    }

    // Visibility keys. Older cards keep the keys they already used so existing choices carry over.
    var visibilityKey: String {
        switch self {
        case .summary: return "homeShowSummary"
        case .tirGoal: return "homeShowTIRGoal"
        case .quick: return "homeShowQuickActions"
        default: return "homeShow_" + rawValue
        }
    }

    var defaultVisible: Bool { true }

    static let defaultOrder: [HomeCardID] = [.ring, .summary, .tirGoal, .goals, .quick, .stats, .conversation]

    static func ordered(from stored: String) -> [HomeCardID] {
        var result = stored.split(separator: ",").compactMap { HomeCardID(rawValue: String($0)) }
        var seen = Set<HomeCardID>()
        result = result.filter { seen.insert($0).inserted }
        for card in defaultOrder where !seen.contains(card) {
            // New cards land in their default position relative to the first card that follows them.
            result.append(card)
        }
        return result
    }

    static func serialize(_ cards: [HomeCardID]) -> String {
        cards.map(\.rawValue).joined(separator: ",")
    }
}

struct DashboardSettingsView: View {
    @AppStorage("homeCardOrder") private var stored = ""
    @AppStorage("homeCardSpacing") private var spacing = 12
    @AppStorage("homeStatGMI") private var showGMI = false
    @AppStorage("homeStatLows") private var showLows = false
    @AppStorage("homeStatHigh") private var showHigh = false
    @AppStorage("homeStatLow") private var showLow = false
    @AppStorage("homeStatCV") private var showCV = false
    @AppStorage("homeStatAvg") private var showAvg = true
    @AppStorage("homeStatTIR") private var showTIR = true
    @AppStorage("homeStatCarbs") private var showCarbs = true
    @AppStorage("homeStatInsulin") private var showInsulin = true
    @State private var version = 0

    private var cards: [HomeCardID] { HomeCardID.ordered(from: stored) }

    private func binding(_ card: HomeCardID) -> Binding<Bool> {
        Binding(
            get: { AlertDefaults.bool(card.visibilityKey, card.defaultVisible) },
            set: { UserDefaults.standard.set($0, forKey: card.visibilityKey); version += 1 }
        )
    }

    var body: some View {
        List {
            Section {
                ForEach(cards) { card in
                    Toggle(isOn: binding(card)) {
                        Label(card.title, systemImage: card.icon)
                    }
                }
                .onMove { from, to in
                    var updated = cards
                    updated.move(fromOffsets: from, toOffset: to)
                    stored = HomeCardID.serialize(updated)
                }
            } header: {
                Text("Home Cards")
            } footer: {
                Text("Drag the handles to reorder. Use the switches to show or hide a card.")
            }
            .id(version)

            Section("Stat Cards") {
                Toggle("Average", isOn: $showAvg)
                Toggle("Time in Range", isOn: $showTIR)
                Toggle("Total Carbs", isOn: $showCarbs)
                Toggle("Total Insulin", isOn: $showInsulin)
                Toggle("GMI (estimated A1C)", isOn: $showGMI)
                Toggle("Low Episodes", isOn: $showLows)
                Toggle("Highest Reading", isOn: $showHigh)
                Toggle("Lowest Reading", isOn: $showLow)
                Toggle("Variability (CV)", isOn: $showCV)
            }

            Section("Spacing") {
                Picker("Between cards", selection: $spacing) {
                    Text("Tight").tag(8)
                    Text("Normal").tag(12)
                    Text("Roomy").tag(18)
                }
                .pickerStyle(.segmented)
            }

            Section {
                Button("Reset Layout", role: .destructive) {
                    stored = ""
                    spacing = 12
                    for card in HomeCardID.allCases { UserDefaults.standard.removeObject(forKey: card.visibilityKey) }
                    version += 1
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Home Dashboard")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }
}
