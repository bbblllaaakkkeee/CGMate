//
//  CustomizeSettings.swift
//  CGMate
//
//  New customization screens under Options, plus the Home quick actions.
//

import SwiftUI
import UserNotifications

struct CustomizeSection: View {
    var body: some View {
        Section("Customize") {
            NavigationLink { UnitsProfileSettingsView() } label: { Label("Units & Profile", systemImage: "ruler") }
            NavigationLink { GlucoseRangeSettingsView() } label: { Label("Target Range", systemImage: "scope") }
            NavigationLink { MealJournalView(embedded: true) } label: { Label("Meal Journal", systemImage: "camera.viewfinder") }
            NavigationLink { ChartSettingsView() } label: { Label("Colors & Charts", systemImage: "paintpalette") }
            NavigationLink { CardSettingsView() } label: { Label("Stat Cards", systemImage: "square.grid.2x2") }
            NavigationLink { WatchSettingsView() } label: { Label("Apple Watch", systemImage: "applewatch") }
            NavigationLink { AlertSettingsView() } label: { Label("Alerts & Reminders", systemImage: "bell.badge") }
            NavigationLink { MealSettingsView() } label: { Label("Meals & Carbs", systemImage: "fork.knife") }
            NavigationLink { SmartSettingsView() } label: { Label("Insights & Planning", systemImage: "wand.and.stars") }
            NavigationLink { CoachSettingsView() } label: { Label("Coach", systemImage: "sparkles") }
            NavigationLink { HealthSettingsView() } label: { Label("Apple Health", systemImage: "heart.fill") }
            NavigationLink { HomeSettingsView() } label: { Label("Home Screen", systemImage: "house") }
            NavigationLink { MiddleTabSettingsView() } label: { Label("Middle Tab Layout", systemImage: "rectangle.grid.1x2") }
            NavigationLink { InsulinAppHandoffSettingsView() } label: { Label("Insulin App Handoff", systemImage: "arrow.up.forward.app") }
            NavigationLink { DashboardSettingsView() } label: { Label("Dashboard Layout", systemImage: "rectangle.3.group") }
            NavigationLink { GoalsSettingsView() } label: { Label("Daily Goals & Streaks", systemImage: "flame") }
            NavigationLink { InsightsSettingsView() } label: { Label("Heatmap & Compare", systemImage: "square.grid.3x3.fill") }
            NavigationLink { ScanSettingsView() } label: { Label("Label Scanning", systemImage: "text.viewfinder") }
            NavigationLink { MealToolsSettingsView() } label: { Label("Meal Tools", systemImage: "fork.knife.circle") }
            NavigationLink { ShareCardSettingsView() } label: { Label("Share Cards", systemImage: "rectangle.on.rectangle.angled") }
            NavigationLink { SiriSettingsView() } label: { Label("Siri & Shortcuts", systemImage: "mic") }
            NavigationLink { StandBySettingsView() } label: { Label("StandBy Widget", systemImage: "moon.stars") }
            NavigationLink { PrivacySettingsView() } label: { Label("Privacy & Security", systemImage: "lock.shield") }
            NavigationLink { SharingSettingsView() } label: { Label("Sharing", systemImage: "square.and.arrow.up") }
            NavigationLink { AISharingSettingsView() } label: { Label("AI & Data Sharing", systemImage: "hand.raised") }
            NavigationLink { ConnectionTestView() } label: { Label("Connection", systemImage: "antenna.radiowaves.left.and.right") }
            NavigationLink { DeskDisplayView() } label: { Label("Desk Display", systemImage: "display") }
            NavigationLink { CloudSyncSettingsView() } label: { Label("iCloud Sync", systemImage: "icloud") }
            NavigationLink { MealResultSettingsView() } label: { Label("Meal Result Format", systemImage: "text.alignleft") }
            NavigationLink { ExportDataView() } label: { Label("Export Data", systemImage: "square.and.arrow.up.on.square") }
            NavigationLink { AboutSettingsView() } label: { Label("About", systemImage: "info.circle") }
        }
    }
}

// MARK: CGMate+ Features Settings

struct CGMatePlusSettingsView: View {
    @AppStorage(CGMatePlusKeys.preBolusCountdown) private var preBolusCountdown = true
    @AppStorage(CGMatePlusKeys.preBolusMinutes) private var preBolusMinutes = 15
    @AppStorage(CGMatePlusKeys.mealCheckIn) private var mealCheckIn = true
    @AppStorage(CGMatePlusKeys.nearbyPlaces) private var nearbyPlaces = true
    @AppStorage(CGMatePlusKeys.hypoCard) private var hypoCard = true
    @AppStorage(CGMatePlusKeys.siteSensorTracker) private var siteSensorTracker = true
    @AppStorage(CGMatePlusKeys.exerciseChips) private var exerciseChips = true
    @AppStorage(CGMatePlusKeys.weeklySnapshot) private var weeklySnapshot = true
    @AppStorage(ImageCompressionMode.storageKey) private var compressionMode: ImageCompressionMode = .eco
    @AppStorage(CarbeticFeatureKeys.absorptionBadge) private var showAbsorptionBadge = true
    @AppStorage(CarbeticFeatureKeys.multiAngleScan) private var multiAngleScan = true
    @AppStorage(CarbeticFeatureKeys.recipeLookup) private var recipeLookup = true

    var body: some View {
        Form {
            Section("Home Screen Cards") {
                Toggle("Hypo / Rescue Carb Card", isOn: $hypoCard)
                Toggle("2-Hour Meal Check-In Card", isOn: $mealCheckIn)
                Toggle("Pump Site & CGM Sensor Tracker", isOn: $siteSensorTracker)
                Toggle("1-Tap Exercise & Stress Chips", isOn: $exerciseChips)
            }

            Section {
                Toggle("Pre-Bolus Countdown Banner", isOn: $preBolusCountdown)
                if preBolusCountdown {
                    Stepper("Default Pre-Bolus: \(preBolusMinutes) min", value: $preBolusMinutes, in: 5...30, step: 5)
                }
            } header: {
                Text("Pre-Bolus Timer")
            } footer: {
                Text("Automatically starts a countdown on Home when you copy carbs to your insulin app.")
            }

            Section {
                Toggle("Nearby Restaurant Recall (Location)", isOn: $nearbyPlaces)
                Toggle("7-Day Endo Snapshot in Statistics", isOn: $weeklySnapshot)
                Toggle("Absorption Time & FPU Badge", isOn: $showAbsorptionBadge)
                Toggle("Multi-Angle Meal Scan", isOn: $multiAngleScan)
                Toggle("Recipe Link / Text Lookup", isOn: $recipeLookup)
            } header: {
                Text("Food & Reports")
            }

            Section {
                Picker("Photo Compression", selection: $compressionMode) {
                    ForEach(ImageCompressionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            } header: {
                Text("AI Token & Credit Saver")
            } footer: {
                Text("Eco (512px) cuts vision tokens by ~70–80% while keeping meal items recognizable.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("CGMate+ Features")
    }
}

// MARK: Insulin App Handoff

struct InsulinAppHandoffSettingsView: View {
    @AppStorage(InsulinAppTarget.targetKey) private var target: InsulinAppTarget = .trio
    @AppStorage(InsulinAppTarget.customSchemeKey) private var customScheme = ""

    var body: some View {
        Form {
            Section {
                ForEach(InsulinAppTarget.allCases) { option in
                    Button {
                        target = option
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.displayName)
                                    .foregroundStyle(.primary)
                                if !option.defaultScheme.isEmpty {
                                    Text("\(option.defaultScheme)://")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if target == option {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                }
            } header: {
                Text("Target App")
            } footer: {
                Text("CGMate copies your carb total to the clipboard and opens the selected app.")
            }

            if target == .custom {
                Section {
                    TextField("e.g. mytrio", text: $customScheme)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Custom URL Scheme")
                } footer: {
                    Text("Enter the URL scheme without :// (for example, mytrio). Useful if two DIY apps on your phone both register Trio:// (like Trio and Tai); set APP_URL_SCHEME = mytrio in Trio's ConfigOverride.xcconfig.")
                }
            } else {
                Section {
                    Text("Note: If another DIY app on your phone (such as Tai) also registers Trio://, iOS may open that app instead. You can pick Custom URL Scheme above and set a unique APP_URL_SCHEME in Trio's ConfigOverride.xcconfig.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Insulin App Handoff")
    }
}

// MARK: Middle Tab Layout

struct MiddleTabSettingsView: View {
    @AppStorage(MiddleTabStyle.storageKey) private var style: MiddleTabStyle = .actionHub

    var body: some View {
        Form {
            Section {
                ForEach(MiddleTabStyle.allCases) { option in
                    Button {
                        withAnimation(.snappy) {
                            style = option
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: option.tabIcon)
                                .foregroundStyle(.tint)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(option.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if style == option {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            } header: {
                Text("Choose Layout")
            } footer: {
                Text("Switches the middle tab between Fuel & Chat, Ask CGMate, Plate & Chat, Trio Co-Pilot, or Classic Messages immediately.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Middle Tab Layout")
    }
}

// MARK: Target range

struct GlucoseRangeSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(GlucoseThresholds.lowKey) private var low = 70
    @AppStorage(GlucoseThresholds.highKey) private var high = 180

    var body: some View {
        Form {
            Section("Presets") {
                preset("Standard (70-180)", 70, 180)
                preset("Pregnancy (63-140)", 63, 140)
                preset("Tight (70-140)", 70, 140)
            }
            Section {
                Stepper("Low: \(GlucoseUnit.string(low)) \(GlucoseUnit.label)", value: $low, in: 50...100, step: 1)
                Stepper("High: \(GlucoseUnit.string(high)) \(GlucoseUnit.label)", value: $high, in: 120...300, step: 5)
            } footer: {
                Text("Time in range, chart lines, colors, the PDF report and the coach all use this range. Most adults use 70-180. Ask your care team before changing it.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Target Range")
        .onDisappear { Task { await appModel.loadData() } }
    }

    private func preset(_ title: String, _ newLow: Int, _ newHigh: Int) -> some View {
        Button {
            low = newLow
            high = newHigh
        } label: {
            HStack {
                Text(title)
                Spacer()
                if low == newLow && high == newHigh { Image(systemName: "checkmark") }
            }
        }
        .foregroundStyle(.primary)
    }
}

// MARK: Alerts and reminders

struct AlertSettingsView: View {
    var body: some View {
        NotificationsSettingsView()
    }
}

struct MealReminderRow: View {
    let slot: (key: String, label: String, defaultMinutes: Int)
    @AppStorage private var on: Bool
    @AppStorage private var minutes: Int

    init(slot: (key: String, label: String, defaultMinutes: Int)) {
        self.slot = slot
        _on = AppStorage(wrappedValue: false, "mealRemind-\(slot.key)")
        _minutes = AppStorage(wrappedValue: slot.defaultMinutes, "mealRemindTime-\(slot.key)")
    }

    private var time: Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date() },
            set: { newValue in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }

    var body: some View {
        Group {
            Toggle(slot.label, isOn: $on)
            if on {
                DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
            }
        }
        .onChange(of: on) { _, _ in MealReminders.sync() }
        .onChange(of: minutes) { _, _ in MealReminders.sync() }
    }
}

// MARK: Meals

struct MealSettingsView: View {
    @AppStorage("netCarbs") private var netCarbs = false
    @AppStorage("showGI") private var showGI = true
    @AppStorage("preBolusMinutes") private var preBolus = 15

    var body: some View {
        Form {
            Section {
                Toggle("Use Net Carbs", isOn: $netCarbs)
            } footer: {
                Text("Subtracts fiber from carbs in the meal library, and logs the net amount to Nightscout. Only turn this on if your care team counts carbs this way.")
            }
            Section {
                Toggle("Show Glycemic Index", isOn: $showGI)
            } footer: {
                Text("Approximate values matched by food name. They vary with ripeness, cooking and what you eat with the food.")
            }
            Section {
                Stepper("Default pre-bolus: \(preBolus) min", value: $preBolus, in: 5...45, step: 5)
            } footer: {
                Text("Used by the reminder in the meal log screen.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Meals & Carbs")
    }
}

// MARK: Coach

struct CoachSettingsView: View {
    @AppStorage("coachDetail") private var detail = "normal"
    @AppStorage("coachIncludeMeals") private var includeMeals = true
    @AppStorage("coachIncludeEvents") private var includeEvents = true

    var body: some View {
        Form {
            Section("Answer length") {
                Picker("Length", selection: $detail) {
                    Text("Brief").tag("brief")
                    Text("Normal").tag("normal")
                    Text("Detailed").tag("detailed")
                }
                .pickerStyle(.segmented)
            }
            Section {
                Toggle("Include meal responses", isOn: $includeMeals)
                Toggle("Include tagged events", isOn: $includeEvents)
            } footer: {
                Text("Choose what the coach is allowed to read from your data when it answers.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Coach")
    }
}

extension CoachContext {
    static var includeMeals: Bool { AlertDefaults.bool("coachIncludeMeals", true) }
    static var includeEvents: Bool { AlertDefaults.bool("coachIncludeEvents", true) }

    static func styledInstructions() -> String {
        let detail = UserDefaults.standard.string(forKey: "coachDetail") ?? "normal"
        let words = detail == "brief" ? "100" : (detail == "detailed" ? "320" : "180")
        return instructions.replacingOccurrences(of: "under 180 words", with: "under \(words) words")
    }
}

// MARK: Apple Health

struct HealthSettingsView: View {
    @State private var health = HealthSync.shared
    @AppStorage("healthImportWorkouts") private var workouts = true
    @AppStorage("healthImportWeight") private var weight = true
    @AppStorage("healthSyncEnabled") private var connected = false

    var body: some View {
        Form {
            Section {
                if connected {
                    Button("Sync Now", systemImage: "arrow.triangle.2.circlepath") { Task { await health.sync() } }
                    Button("Disconnect", role: .destructive) { health.disconnect() }
                } else {
                    Button("Connect Apple Health", systemImage: "heart.fill") { Task { await health.connect() } }
                }
                Text(health.status).font(.footnote).foregroundStyle(.secondary)
            } footer: {
                Text("CGMate only reads from Health. Workouts become Exercise events the coach knows about, and weight appears in Body & A1C. Needs the HealthKit capability added to the CGMate target in Xcode (Signing & Capabilities > + Capability > HealthKit).")
            }
            if connected {
                Section("Import") {
                    Toggle("Workouts as Exercise events", isOn: $workouts)
                    Toggle("Weight", isOn: $weight)
                }
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Apple Health")
    }
}

// MARK: Home screen

struct HomeSettingsView: View {
    @AppStorage("homeShowQuickActions") private var quick = true
    @AppStorage("homeShowSummary") private var summary = true
    @AppStorage("homeShowTIRGoal") private var goal = true

    var body: some View {
        Form {
            Section {
                Toggle("Quick Actions", isOn: $quick)
                Toggle("Yesterday Summary", isOn: $summary)
                Toggle("Time in Range Goal", isOn: $goal)
            } footer: {
                Text("Choose which cards appear on Home.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Home Screen")
    }
}

struct HomeSectionModifier: ViewModifier {
    @AppStorage private var show: Bool

    init(key: String) {
        _show = AppStorage(wrappedValue: true, key)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if show { content }
    }
}

extension View {
    func homeSection(_ key: String) -> some View { modifier(HomeSectionModifier(key: key)) }
}

struct QuickActionsRow: View {
    @AppStorage("homeShowQuickActions") private var show = true

    var body: some View {
        if show {
            HStack(spacing: 10) {
                action("Meals", "fork.knife") { QuickRoute.shared.showLibrary = true }
                action("Journal", "camera.viewfinder") { QuickRoute.shared.showJournal = true }
                action("Body", "scalemass") { QuickRoute.shared.showBody = true }
            }
        }
    }

    private func action(_ title: String, _ icon: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

// MARK: Privacy and sharing

struct PrivacySettingsView: View {
    @AppStorage("appLockEnabled") private var lockEnabled = false
    @AppStorage("hideInSwitcher") private var hideInSwitcher = false

    var body: some View {
        Form {
            Section {
                Toggle("Require Face ID", isOn: $lockEnabled)
            } footer: {
                Text("Locks CGMate whenever you leave the app. Uses your device passcode if Face ID isn't available.")
            }
            Section {
                Toggle("Hide in App Switcher", isOn: $hideInSwitcher)
            } footer: {
                Text("Covers your glucose data when CGMate appears in the app switcher.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Privacy & Security")
    }
}

struct SharingSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("shareName") private var name = ""

    private var statusText: String {
        guard let latest = appModel.stats.latest else { return "No glucose data yet." }
        let minutes = max(0, Int(Date().timeIntervalSince(latest.date) / 60))
        var text = "\(name.isEmpty ? "Glucose" : name): \(GlucoseUnit.string(latest.sgv)) \(GlucoseUnit.label), \(minutes) min ago"
        if let tir = appModel.tirToday?.percent {
            text += ". Time in range today \(tir)%"
        }
        return text
    }

    var body: some View {
        Form {
            Section {
                TextField("Name shown in shared text", text: $name)
                ShareLink(item: statusText) {
                    Label("Share Current Status", systemImage: "square.and.arrow.up")
                }
                Text(statusText).font(.footnote).foregroundStyle(.secondary)
            } footer: {
                Text("Sends a short text with your latest reading and today's time in range through Messages, Mail or any share target.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Sharing")
    }
}
