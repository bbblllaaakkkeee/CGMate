//
//  StandBySettings.swift
//  CGMate
//
//  Options, StandBy & Widgets: how the StandBy glucose widget looks.
//  Settings are copied to the shared app group so the widget can read them.
//

import SwiftUI
import WidgetKit

enum WidgetPrefs {
    // Copies display settings and recent readings into the shared container for widgets.
    @MainActor
    static func sync(entries: [GlucoseEntry]? = nil) {
        let std = UserDefaults.standard
        for name in ["group.CGMate", "group.cgmate"] {
            guard let d = UserDefaults(suiteName: name) else { continue }
            d.set(std.string(forKey: "sbBackground") ?? "black", forKey: "sbBackground")
            d.set(AlertDefaults.bool("sbShowChart", true), forKey: "sbShowChart")
            d.set(AlertDefaults.bool("sbShowTIR", true), forKey: "sbShowTIR")
            d.set(AlertDefaults.bool("sbShowAge", true), forKey: "sbShowAge")
            d.set(AlertDefaults.bool("sbShowArrow", true), forKey: "sbShowArrow")
            d.set(GlucoseThresholds.low, forKey: "widgetLow")
            d.set(GlucoseThresholds.high, forKey: "widgetHigh")
            d.set(ChartPrefs.shared.lowHex, forKey: "widgetHexLow")
            d.set(ChartPrefs.shared.midHex, forKey: "widgetHexMid")
            d.set(ChartPrefs.shared.highHex, forKey: "widgetHexHigh")
            if let entries {
                let cutoff = Date().addingTimeInterval(-3 * 3600)
                let recent = entries.filter { $0.date >= cutoff }.sorted { $0.date < $1.date }
                d.set(recent.flatMap { [$0.date.timeIntervalSince1970, Double($0.sgv)] }, forKey: "widgetSeries")
            }
        }
        WidgetCenter.shared.reloadTimelines(ofKind: "CGMateStandBy")
    }
}

struct StandBySettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("sbBackground") private var background = "black"
    @AppStorage("sbShowChart") private var showChart = true
    @AppStorage("sbShowTIR") private var showTIR = true
    @AppStorage("sbShowAge") private var showAge = true
    @AppStorage("sbShowArrow") private var showArrow = true

    var body: some View {
        Form {
            Section {
                Picker("Background", selection: $background) {
                    Text("Black").tag("black")
                    Text("Transparent").tag("clear")
                    Text("Tinted by glucose zone").tag("zone")
                }
            } header: {
                Text("Look")
            } footer: {
                Text("Black blends into StandBy. Transparent lets your wallpaper or the Home Screen show through. Colors follow Colors & Charts.")
            }
            Section("Show") {
                Toggle("Trend arrow", isOn: $showArrow)
                Toggle("How old the reading is", isOn: $showAge)
                Toggle("Today's time in range", isOn: $showTIR)
                Toggle("3-hour trend line", isOn: $showChart)
            }
            Section {
                Text("Add it in StandBy: lay your iPhone on its side while charging, swipe to the widget stack, press and hold, tap +, then pick Glucose for StandBy. It also works on the Home Screen. In night mode StandBy tints widgets red automatically.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("StandBy & Widgets")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .onChange(of: background) { _, _ in WidgetPrefs.sync() }
        .onChange(of: showChart) { _, _ in WidgetPrefs.sync() }
        .onChange(of: showTIR) { _, _ in WidgetPrefs.sync() }
        .onChange(of: showAge) { _, _ in WidgetPrefs.sync() }
        .onChange(of: showArrow) { _, _ in WidgetPrefs.sync() }
        .onAppear { WidgetPrefs.sync(entries: appModel.recentEntries) }
    }
}
