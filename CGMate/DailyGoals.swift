//
//  DailyGoals.swift
//  CGMate
//
//  Daily goals and streaks: time in range, no lows, meals logged and steps.
//

import SwiftUI

enum GoalKind: String, CaseIterable, Identifiable {
    case timeInRange, noLows, meals, steps

    var id: String { rawValue }

    var title: String {
        switch self {
        case .timeInRange: return "Time in Range"
        case .noLows: return "No Lows"
        case .meals: return "Meals Logged"
        case .steps: return "Steps"
        }
    }

    var icon: String {
        switch self {
        case .timeInRange: return "target"
        case .noLows: return "arrow.down.heart"
        case .meals: return "fork.knife"
        case .steps: return "figure.walk"
        }
    }

    var defaultEnabled: Bool { self == .timeInRange }
    var defaultTarget: Int {
        switch self {
        case .timeInRange: return 70
        case .noLows: return 0
        case .meals: return 3
        case .steps: return 8000
        }
    }
}

struct GoalProgress {
    var fraction: Double
    var detail: String
    var met: Bool
}

enum GoalStore {
    static let historyKey = "goalHistory"

    static func enabled(_ kind: GoalKind) -> Bool { AlertDefaults.bool("goalOn_" + kind.rawValue, kind.defaultEnabled) }
    static var enabledKinds: [GoalKind] { GoalKind.allCases.filter { enabled($0) } }

    static func target(_ kind: GoalKind) -> Int {
        if kind == .timeInRange { return AlertDefaults.int("tirGoalPercent", 70) }
        return AlertDefaults.int("goalTarget_" + kind.rawValue, kind.defaultTarget)
    }

    static var lapsePromptEnabled: Bool { AlertDefaults.bool("goalLapsePrompt", true) }
    static var lapseMinimum: Int { AlertDefaults.int("goalLapseMinimum", 3) }

    // MARK: Dates

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static func startOfDay(_ date: Date) -> Date { Calendar.current.startOfDay(for: date) }
    private static func previousDay(_ date: Date) -> Date { Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date }

    // MARK: Storage

    static func history() -> [String: [String: Bool]] {
        guard let data = UserDefaults.standard.data(forKey: historyKey),
              let decoded = try? JSONDecoder().decode([String: [String: Bool]].self, from: data) else { return [:] }
        return decoded
    }

    private static func save(history: [String: [String: Bool]]) {
        if let data = try? JSONEncoder().encode(history) { UserDefaults.standard.set(data, forKey: historyKey) }
    }

    private static func restartKey(_ kind: GoalKind) -> String { "goalRestart_" + kind.rawValue }
    private static func forgivenKey(_ kind: GoalKind) -> String { "goalForgiven_" + kind.rawValue }
    private static func handledKey(_ kind: GoalKind) -> String { "goalLapseHandled_" + kind.rawValue }

    static func forgiven(_ kind: GoalKind) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: forgivenKey(kind)) ?? [])
    }

    static func restartDay(_ kind: GoalKind) -> String? {
        UserDefaults.standard.string(forKey: restartKey(kind))
    }

    // MARK: Evaluating days

    static func dayEntries(_ entries: [GlucoseEntry], on day: Date) -> [GlucoseEntry] {
        let start = startOfDay(day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
        return entries.filter { $0.date >= start && $0.date < end }
    }

    static func mealCount(_ treatments: [Treatment], on day: Date) -> Int {
        let start = startOfDay(day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
        return treatments.filter { $0.date >= start && $0.date < end && ($0.carbs ?? 0) > 0 }.count
    }

    static func progress(_ kind: GoalKind, entries: [GlucoseEntry], treatments: [Treatment], steps: Int?, on day: Date = Date()) -> GoalProgress {
        let target = GoalStore.target(kind)
        switch kind {
        case .timeInRange:
            let dayData = dayEntries(entries, on: day)
            guard !dayData.isEmpty else { return GoalProgress(fraction: 0, detail: "No readings yet", met: false) }
            let low = GlucoseThresholds.low, high = GlucoseThresholds.high
            let pct = Double(dayData.filter { $0.sgv >= low && $0.sgv <= high }.count) / Double(dayData.count) * 100
            return GoalProgress(fraction: min(pct / Double(max(target, 1)), 1), detail: "\(Int(pct.rounded()))% of \(target)%", met: pct >= Double(target))
        case .noLows:
            let dayData = dayEntries(entries, on: day)
            guard !dayData.isEmpty else { return GoalProgress(fraction: 0, detail: "No readings yet", met: false) }
            let lows = LowEpisodes.count(in: dayData)
            return GoalProgress(fraction: lows == 0 ? 1 : 0, detail: lows == 0 ? "No lows so far" : "\(lows) low\(lows == 1 ? "" : "s")", met: lows == 0)
        case .meals:
            let count = mealCount(treatments, on: day)
            return GoalProgress(fraction: min(Double(count) / Double(max(target, 1)), 1), detail: "\(count) of \(target) meals", met: count >= target)
        case .steps:
            guard let steps else { return GoalProgress(fraction: 0, detail: "Connect Apple Health", met: false) }
            return GoalProgress(fraction: min(Double(steps) / Double(max(target, 1)), 1), detail: "\(steps.formatted()) of \(target.formatted())", met: steps >= target)
        }
    }

    // Records finished days so streaks keep counting beyond the days currently loaded.
    static func refresh(entries: [GlucoseEntry], treatments: [Treatment], steps: Int?) {
        guard let oldest = entries.map(\.date).min() else { return }
        var hist = history()
        let cal = Calendar.current
        let today = startOfDay(Date())
        let groups = Dictionary(grouping: entries) { cal.startOfDay(for: $0.date) }
        for (day, dayData) in groups {
            // Skip the first loaded day when only part of it was downloaded.
            if day == cal.startOfDay(for: oldest), oldest > day.addingTimeInterval(3 * 3600), day != today { continue }
            guard dayData.count >= (day == today ? 6 : 100) else { continue }
            var record = hist[dayKey(day)] ?? [:]
            for kind in [GoalKind.timeInRange, .noLows, .meals] {
                record[kind.rawValue] = progress(kind, entries: entries, treatments: treatments, steps: nil, on: day).met
            }
            hist[dayKey(day)] = record
        }
        if let steps {
            var record = hist[dayKey(today)] ?? [:]
            record[GoalKind.steps.rawValue] = steps >= target(.steps)
            hist[dayKey(today)] = record
        }
        let cutoff = dayKey(cal.date(byAdding: .day, value: -120, to: today) ?? today)
        hist = hist.filter { $0.key >= cutoff }
        save(history: hist)
    }

    // MARK: Streaks

    static func streak(_ kind: GoalKind, endingAt end: Date = Date()) -> Int {
        let hist = history()
        let skip = forgiven(kind)
        let restart = restartDay(kind)
        let today = startOfDay(Date())
        var day = startOfDay(end)
        var count = 0
        var guardCount = 0
        while guardCount < 400 {
            guardCount += 1
            let key = dayKey(day)
            if let restart, key < restart { break }
            if skip.contains(key) {
                day = previousDay(day)
                continue
            }
            let met = hist[key]?[kind.rawValue]
            if met == true {
                count += 1
            } else if day == today && met != true {
                // Today isn't finished yet, so it doesn't break the streak.
            } else {
                break
            }
            day = previousDay(day)
        }
        return count
    }

    static var overallStreak: Int {
        let kinds = enabledKinds
        guard !kinds.isEmpty else { return 0 }
        return kinds.map { streak($0) }.min() ?? 0
    }

    static var bestStreak: Int { enabledKinds.map { streak($0) }.max() ?? 0 }

    static func dayMet(_ date: Date) -> Bool? {
        let kinds = enabledKinds
        guard !kinds.isEmpty, let record = history()[dayKey(date)] else { return nil }
        var all = true
        for kind in kinds {
            guard let met = record[kind.rawValue] else { return nil }
            if !met { all = false }
        }
        return all
    }

    // MARK: Lapses

    struct Lapse: Identifiable {
        let kind: GoalKind
        let length: Int
        var id: String { kind.rawValue }
    }

    static func pendingLapse() -> Lapse? {
        guard lapsePromptEnabled else { return nil }
        let today = startOfDay(Date())
        let yesterday = previousDay(today)
        let dayBefore = previousDay(yesterday)
        let yKey = dayKey(yesterday)
        let hist = history()
        for kind in enabledKinds {
            guard hist[yKey]?[kind.rawValue] == false,
                  !forgiven(kind).contains(yKey),
                  UserDefaults.standard.string(forKey: handledKey(kind)) != yKey else { continue }
            let length = streak(kind, endingAt: dayBefore)
            if length >= lapseMinimum { return Lapse(kind: kind, length: length) }
        }
        return nil
    }

    static func keepStreak(_ lapse: Lapse) {
        let yKey = dayKey(previousDay(startOfDay(Date())))
        var skip = forgiven(lapse.kind)
        skip.insert(yKey)
        UserDefaults.standard.set(Array(skip), forKey: forgivenKey(lapse.kind))
        UserDefaults.standard.set(yKey, forKey: handledKey(lapse.kind))
    }

    static func startFresh(_ lapse: Lapse) {
        let yKey = dayKey(previousDay(startOfDay(Date())))
        UserDefaults.standard.set(dayKey(startOfDay(Date())), forKey: restartKey(lapse.kind))
        UserDefaults.standard.set(yKey, forKey: handledKey(lapse.kind))
    }

    static func resetAll() {
        for kind in GoalKind.allCases {
            UserDefaults.standard.set(dayKey(startOfDay(Date())), forKey: restartKey(kind))
            UserDefaults.standard.removeObject(forKey: forgivenKey(kind))
        }
    }
}

struct GoalsCard: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("goalShowWeek") private var showWeek = true
    @AppStorage("goalShowStreaks") private var showStreaks = true
    @State private var version = 0
    @State private var lapse: GoalStore.Lapse?
    @State private var showShare = false

    private var steps: Int? { HealthSync.shared.stepsToday }

    var body: some View {
        let kinds = GoalStore.enabledKinds
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "flame.fill").foregroundStyle(.orange)
                Text("Daily Goals").font(.subheadline.bold())
                Spacer()
                if showStreaks {
                    let streak = GoalStore.overallStreak
                    Text(streak == 1 ? "1 day streak" : "\(streak) day streak")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(streak > 0 ? .orange : .secondary)
                }
                Button { showShare = true } label: {
                    Image(systemName: "square.and.arrow.up").font(.caption).foregroundStyle(.secondary)
                }
            }
            if kinds.isEmpty {
                Text("Turn on a goal in Options, Daily Goals.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(kinds) { kind in
                    goalRow(kind)
                }
                if showWeek { weekDots }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .id(version)
        .task(id: appModel.recentEntries.count) { refresh() }
        .onAppear { refresh() }
        .confirmationDialog(
            lapse.map { "Your \($0.length)-day \($0.kind.title) streak ended" } ?? "Streak ended",
            isPresented: Binding(get: { lapse != nil }, set: { if !$0 { lapse = nil } }),
            titleVisibility: .visible
        ) {
            if let current = lapse {
                Button("Keep my streak") { GoalStore.keepStreak(current); lapse = nil; version += 1 }
                Button("Start fresh", role: .destructive) { GoalStore.startFresh(current); lapse = nil; version += 1 }
            }
        } message: {
            Text("You missed yesterday's goal. Keep the streak going, or start counting from today.")
        }
        .sheet(isPresented: $showShare) {
            ShareCardSheet(initialKind: .streak)
        }
    }

    private func refresh() {
        GoalStore.refresh(entries: appModel.recentEntries, treatments: appModel.recentTreatments, steps: steps)
        version += 1
        if lapse == nil { lapse = GoalStore.pendingLapse() }
    }

    private func goalRow(_ kind: GoalKind) -> some View {
        let p = GoalStore.progress(kind, entries: appModel.recentEntries, treatments: appModel.recentTreatments, steps: steps)
        let streak = GoalStore.streak(kind)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: p.met ? "checkmark.circle.fill" : kind.icon)
                    .foregroundStyle(p.met ? GlucoseZone.inRange.color : appModel.selectedTheme.color)
                    .frame(width: 20)
                Text(kind.title).font(.caption.weight(.semibold))
                Spacer()
                Text(p.detail).font(.caption2).foregroundStyle(.secondary)
                if showStreaks && streak > 0 {
                    Label("\(streak)", systemImage: "flame.fill")
                        .font(.caption2.weight(.bold)).foregroundStyle(.orange)
                        .labelStyle(.titleAndIcon)
                }
            }
            ProgressView(value: p.fraction)
                .tint(p.met ? GlucoseZone.inRange.color : appModel.selectedTheme.color)
        }
    }

    private var weekDots: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let days = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        let f = DateFormatter()
        f.dateFormat = "EEEEE"
        return HStack {
            ForEach(days, id: \.self) { day in
                VStack(spacing: 3) {
                    Circle()
                        .fill(dotColor(day))
                        .frame(width: 14, height: 14)
                        .overlay {
                            if GoalStore.dayMet(day) == true {
                                Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.white)
                            }
                        }
                    Text(f.string(from: day)).font(.system(size: 9)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func dotColor(_ day: Date) -> Color {
        switch GoalStore.dayMet(day) {
        case .some(true): return GlucoseZone.inRange.color
        case .some(false): return .secondary.opacity(0.35)
        case .none: return .secondary.opacity(0.15)
        }
    }
}

struct GoalsSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("goalShowWeek") private var showWeek = true
    @AppStorage("goalShowStreaks") private var showStreaks = true
    @AppStorage("goalLapsePrompt") private var lapsePrompt = true
    @AppStorage("goalLapseMinimum") private var lapseMinimum = 3
    @AppStorage("goalOn_timeInRange") private var tirOn = true
    @AppStorage("goalOn_noLows") private var lowsOn = false
    @AppStorage("goalOn_meals") private var mealsOn = false
    @AppStorage("goalOn_steps") private var stepsOn = false
    @AppStorage("goalTarget_meals") private var mealsTarget = 3
    @AppStorage("goalTarget_steps") private var stepsTarget = 8000
    @State private var confirmReset = false

    var body: some View {
        @Bindable var model = appModel
        Form {
            Section {
                Toggle("Time in Range", isOn: $tirOn)
                if tirOn {
                    Stepper("Goal: \(model.tirGoalPercent)% of the day", value: $model.tirGoalPercent, in: 30...100, step: 5)
                }
                Toggle("No Lows", isOn: $lowsOn)
                Toggle("Meals Logged", isOn: $mealsOn)
                if mealsOn { Stepper("At least \(mealsTarget) meals", value: $mealsTarget, in: 1...8) }
                Toggle("Steps", isOn: $stepsOn)
                if stepsOn {
                    Stepper("\(stepsTarget.formatted()) steps", value: $stepsTarget, in: 1000...30000, step: 500)
                }
            } header: {
                Text("Goals")
            } footer: {
                Text("A day counts toward a streak when its goal is met. Steps come from Apple Health, so connect it in Options. Step history only builds up on days you open the app.")
            }
            Section("Display") {
                Toggle("Show streak counts", isOn: $showStreaks)
                Toggle("Show the last 7 days", isOn: $showWeek)
            }
            Section {
                Toggle("Ask me when a streak ends", isOn: $lapsePrompt)
                if lapsePrompt {
                    Stepper("Only for streaks of \(lapseMinimum)+ days", value: $lapseMinimum, in: 2...30)
                }
            } footer: {
                Text("When a streak ends, you can keep it going or start fresh from today.")
            }
            Section {
                Button("Reset All Streaks", role: .destructive) { confirmReset = true }
            }
        }
        .navigationTitle("Daily Goals")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .confirmationDialog("Reset all streaks?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { GoalStore.resetAll() }
        }
    }
}
