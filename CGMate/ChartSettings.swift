//
//  ChartSettings.swift
//  CGMate
//
//  Colors & Charts, Apple Watch, and card visibility settings.
//

import SwiftUI
import Charts
import WatchConnectivity

private func colorBinding(_ hex: Binding<String>) -> Binding<Color> {
    Binding(
        get: { Color(hex: hex.wrappedValue) },
        set: { hex.wrappedValue = $0.hexString }
    )
}

struct ChartSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @Bindable private var prefs = ChartPrefs.shared

    var body: some View {
        Form {
            Section("Preview") {
                ChartPreview()
            }

            Section("Glucose colors") {
                ColorPicker("Low", selection: colorBinding($prefs.lowHex), supportsOpacity: false)
                ColorPicker("In range", selection: colorBinding($prefs.midHex), supportsOpacity: false)
                ColorPicker("High", selection: colorBinding($prefs.highHex), supportsOpacity: false)
                Button("Reset Colors") { prefs.resetColors() }
            }

            Section("Glucose line") {
                Picker("Style", selection: $prefs.lineMode) {
                    Text("Theme gradient").tag("theme")
                    Text("Single color").tag("single")
                    Text("Colored dots").tag("zones")
                }
                if prefs.lineMode == "single" {
                    ColorPicker("Line color", selection: colorBinding($prefs.lineHex), supportsOpacity: false)
                }
                HStack {
                    Text("Thickness")
                    Slider(value: $prefs.lineWidth, in: 1...5, step: 0.5)
                }
                Toggle("Smooth curve", isOn: $prefs.smooth)
            }

            Section("Reference lines") {
                Toggle("Low and high lines", isOn: $prefs.showRange)
                Toggle("Target line", isOn: $prefs.showTarget)
                if prefs.showTarget {
                    Stepper("Target: \(GlucoseUnit.string(prefs.target)) \(GlucoseUnit.label)", value: $prefs.target, in: 90...180, step: 5)
                }
            }

            Section("Markers") {
                Toggle("Meals", isOn: $prefs.showMeals)
                if prefs.showMeals {
                    ColorPicker("Meal color", selection: colorBinding($prefs.mealHex), supportsOpacity: false)
                }
                Toggle("Insulin", isOn: $prefs.showInsulin)
                if prefs.showInsulin {
                    ColorPicker("Insulin color", selection: colorBinding($prefs.insulinHex), supportsOpacity: false)
                }
                Toggle("Coach changes", isOn: $prefs.showChanges)
                Toggle("Amount labels", isOn: $prefs.showLabels)
            }

            Section("Axis") {
                Picker("Top of chart", selection: $prefs.yMax) {
                    Text("Automatic").tag(0)
                    Text("250").tag(250)
                    Text("300").tag(300)
                    Text("350").tag(350)
                    Text("400").tag(400)
                }
            }

            Section {
                Button("Reset Everything", role: .destructive) { prefs.resetAll() }
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Colors & Charts")
    }
}

struct ChartPreview: View {
    @Environment(AppModel.self) private var appModel
    private let prefs = ChartPrefs.shared

    private var entries: [GlucoseEntry] {
        let cutoff = Date().addingTimeInterval(-12 * 3600)
        return appModel.recentEntries.filter { $0.date >= cutoff }.sorted { $0.date < $1.date }
    }

    private var meals: [Treatment] {
        let cutoff = Date().addingTimeInterval(-12 * 3600)
        return appModel.recentTreatments.filter { $0.date >= cutoff && ($0.carbs ?? 0) > 0 }
    }

    private var boluses: [Treatment] {
        let cutoff = Date().addingTimeInterval(-12 * 3600)
        return appModel.recentTreatments.filter { $0.date >= cutoff && ($0.insulin ?? 0) >= 0.5 }
    }

    private func nearest(_ date: Date) -> Int {
        entries.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }?.sgv ?? 120
    }

    var body: some View {
        if entries.isEmpty {
            Text("Your last 12 hours show here once glucose data loads.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Chart {
                if prefs.showRange {
                    RuleMark(y: .value("Low", GlucoseThresholds.low))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(GlucoseZone.low.color.opacity(0.7))
                    RuleMark(y: .value("High", GlucoseThresholds.high))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(GlucoseZone.high.color.opacity(0.7))
                }
                if prefs.showTarget {
                    RuleMark(y: .value("Target", prefs.target))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(GlucoseZone.inRange.color.opacity(0.7))
                }
                ForEach(entries) { entry in
                    LineMark(x: .value("Time", entry.date), y: .value("Glucose", entry.sgv))
                        .foregroundStyle(prefs.lineStyle(theme: appModel.selectedTheme))
                        .interpolationMethod(prefs.smooth ? .catmullRom : .linear)
                        .lineStyle(StrokeStyle(lineWidth: prefs.lineWidth, lineCap: .round, lineJoin: .round))
                }
                if prefs.lineMode == "zones" {
                    ForEach(entries) { entry in
                        PointMark(x: .value("Time", entry.date), y: .value("Glucose", entry.sgv))
                            .foregroundStyle(GlucoseZone.zone(for: entry.sgv).color)
                            .symbolSize(18)
                    }
                }
                if prefs.showMeals {
                    ForEach(meals) { meal in
                        PointMark(x: .value("Time", meal.date), y: .value("Glucose", nearest(meal.date)))
                            .foregroundStyle(Color(hex: prefs.mealHex))
                            .symbol(.circle)
                            .symbolSize(60)
                            .annotation(position: .top) {
                                if prefs.showLabels, let carbs = meal.carbs {
                                    Text("\(Int(carbs))g").font(.caption2)
                                }
                            }
                    }
                }
                if prefs.showInsulin {
                    ForEach(boluses) { dose in
                        PointMark(x: .value("Time", dose.date), y: .value("Glucose", nearest(dose.date)))
                            .foregroundStyle(Color(hex: prefs.insulinHex))
                            .symbol(.triangle)
                            .symbolSize(50)
                            .annotation(position: .bottom) {
                                if prefs.showLabels, let units = dose.insulin {
                                    Text(String(format: "%.1fu", units)).font(.caption2)
                                }
                            }
                    }
                }
            }
            .chartYScale(domain: 40...(prefs.yMax > 0 ? prefs.yMax : 250))
            .glucoseYAxis()
            .frame(height: 190)
        }
    }
}

struct WatchSettingsView: View {
    @AppStorage("watchDirectRefresh") private var directRefresh = true
    @AppStorage("watchChartHours") private var chartHours = 3
    @AppStorage("watchShowArrow") private var showArrow = true
    @AppStorage("watchTapRefresh") private var tapRefresh = true

    var body: some View {
        Form {
            Section("Status") {
                Text(WatchBridge.shared.statusText)
                Button("Send to Watch Now", systemImage: "applewatch") { WatchBridge.shared.repush() }
            }
            Section {
                Toggle("Refresh Directly from Nightscout", isOn: $directRefresh)
            } footer: {
                Text("Lets the watch and complication update on their own, even when your iPhone app is closed. This sends your Nightscout address and API secret to your watch over Apple's secure connection and keeps a copy on the watch. Turn it off to only show data your iPhone pushes.")
            }
            Section("Display") {
                Picker("Chart length", selection: $chartHours) {
                    Text("3 hours").tag(3)
                    Text("6 hours").tag(6)
                    Text("12 hours").tag(12)
                }
                Toggle("Show trend arrow", isOn: $showArrow)
                Toggle("Refresh button on complication", isOn: $tapRefresh)
            }
            Section {
                Text("Colors and your target range follow Colors & Charts and Target Range. To add the complication, edit a watch face and pick CGMate Glucose.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Apple Watch")
        .onChange(of: directRefresh) { _, _ in WatchBridge.shared.repush() }
        .onChange(of: chartHours) { _, _ in WatchBridge.shared.repush() }
        .onChange(of: showArrow) { _, _ in WatchBridge.shared.repush() }
        .onChange(of: tapRefresh) { _, _ in WatchBridge.shared.repush() }
    }
}

struct CardSettingsView: View {
    @AppStorage("homeStatAvg") private var homeAvg = true
    @AppStorage("homeStatTIR") private var homeTIR = true
    @AppStorage("homeStatCarbs") private var homeCarbs = true
    @AppStorage("homeStatInsulin") private var homeInsulin = true
    @AppStorage("statsShowAvg") private var avg = true
    @AppStorage("statsShowTIR") private var tir = true
    @AppStorage("statsShowHigh") private var high = true
    @AppStorage("statsShowLow") private var low = true
    @AppStorage("statsShowCV") private var cv = true
    @AppStorage("statsShowMeals") private var meals = true
    @AppStorage("statsShowSplit") private var split = true
    @AppStorage("statsShowFast") private var fast = true

    var body: some View {
        Form {
            Section("Home stat cards") {
                Toggle("Average", isOn: $homeAvg)
                Toggle("Time in Range", isOn: $homeTIR)
                Toggle("Total Carbs", isOn: $homeCarbs)
                Toggle("Total Insulin", isOn: $homeInsulin)
            }
            Section("Statistics cards") {
                Toggle("Average", isOn: $avg)
                Toggle("Time in Range", isOn: $tir)
                Toggle("Highest", isOn: $high)
                Toggle("Lowest", isOn: $low)
                Toggle("Variability (CV)", isOn: $cv)
                Toggle("Meals per Day", isOn: $meals)
                Toggle("Insulin Split", isOn: $split)
                Toggle("Longest Fast", isOn: $fast)
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Stat Cards")
    }
}
