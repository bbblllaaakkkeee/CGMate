//
//  ShareCards.swift
//  CGMate
//
//  Shareable summary cards: a picture of today, your range, a streak or a comparison.
//

import SwiftUI

enum ShareCardKind: String, CaseIterable, Identifiable {
    case today, range, streak, compare
    var id: String { rawValue }
    var title: String {
        switch self {
        case .today: return "Today"
        case .range: return "Range"
        case .streak: return "Streak"
        case .compare: return "Compare"
        }
    }
}

struct ShareSnapshot {
    var kind: ShareCardKind
    var headline: String
    var subtitle: String
    var percent: Int
    var goal: Int
    var stats: [(label: String, value: String)]
    var streak: Int
    var streakLines: [String]
    var delta: Int?

    @MainActor
    static func make(_ kind: ShareCardKind, model: AppModel) -> ShareSnapshot {
        let showNumbers = AlertDefaults.bool("shareShowNumbers", true)
        let goal = model.tirGoalPercent
        let df = DateFormatter()
        df.dateStyle = .medium
        switch kind {
        case .today:
            let tir = model.tirToday
            let entries = model.recentEntries.filter { Calendar.current.isDateInToday($0.date) }
            let avg = entries.isEmpty ? 0 : Double(entries.map(\.sgv).reduce(0, +)) / Double(entries.count)
            var stats: [(String, String)] = []
            stats.append(("Low episodes", "\(LowEpisodes.count(in: entries))"))
            if showNumbers && !entries.isEmpty { stats.append(("Average", "\(GlucoseUnit.string(avg)) \(GlucoseUnit.label)")) }
            stats.append(("Meals logged", "\(GoalStore.mealCount(model.recentTreatments, on: Date()))"))
            return ShareSnapshot(kind: kind, headline: "Today in range", subtitle: df.string(from: Date()), percent: tir?.percent ?? 0, goal: goal, stats: stats, streak: 0, streakLines: [], delta: nil)
        case .range:
            let s = model.stats
            var stats: [(String, String)] = []
            if showNumbers {
                stats.append(("Average", "\(GlucoseUnit.string(s.average)) \(GlucoseUnit.label)"))
                stats.append(("GMI", String(format: "%.1f%%", 3.31 + 0.02392 * Double(s.average))))
            }
            stats.append(("Variability", String(format: "%.0f%%", model.coefficientOfVariation)))
            stats.append(("Low episodes", "\(LowEpisodes.count(in: s.rangeEntries))"))
            return ShareSnapshot(kind: kind, headline: "Time in range", subtitle: model.rangeTitle, percent: s.timeInRange, goal: goal, stats: stats, streak: 0, streakLines: [], delta: nil)
        case .streak:
            let kinds = GoalStore.enabledKinds
            let lines = kinds.map { "\($0.title): \(GoalStore.streak($0)) day\(GoalStore.streak($0) == 1 ? "" : "s")" }
            return ShareSnapshot(kind: kind, headline: "Day streak", subtitle: kinds.isEmpty ? "Turn on a goal to start" : "All goals met", percent: model.tirToday?.percent ?? 0, goal: goal, stats: [], streak: GoalStore.overallStreak, streakLines: lines, delta: nil)
        case .compare:
            let days = 7
            let now = Date()
            let span = TimeInterval(days) * 86_400
            let cur = PeriodStats.compute(entries: model.recentEntries.filter { $0.date >= now.addingTimeInterval(-span) }, treatments: [], days: Double(days))
            let prev = PeriodStats.compute(entries: model.recentEntries.filter { $0.date >= now.addingTimeInterval(-2 * span) && $0.date < now.addingTimeInterval(-span) }, treatments: [], days: Double(days))
            var stats: [(String, String)] = [("Prior 7 days", "\(Int(prev.timeInRange.rounded()))% in range")]
            if showNumbers { stats.append(("Average", "\(GlucoseUnit.string(cur.average)) \(GlucoseUnit.label)")) }
            stats.append(("Low episodes", "\(cur.lows) (was \(prev.lows))"))
            return ShareSnapshot(kind: kind, headline: "Last 7 days", subtitle: "Compared with the 7 days before", percent: Int(cur.timeInRange.rounded()), goal: goal, stats: stats, streak: 0, streakLines: [], delta: prev.readings > 0 ? Int((cur.timeInRange - prev.timeInRange).rounded()) : nil)
        }
    }
}

struct ShareCardView: View {
    let snapshot: ShareSnapshot
    let style: String
    let name: String
    let watermark: Bool
    let accent: Color
    let gradient: LinearGradient

    private var dark: Bool { style != "light" }
    private var fg: Color { dark ? .white : Color(red: 0.08, green: 0.09, blue: 0.14) }
    private var sub: Color { dark ? .white.opacity(0.7) : .black.opacity(0.55) }

    private var background: AnyShapeStyle {
        switch style {
        case "theme": return AnyShapeStyle(gradient)
        case "light": return AnyShapeStyle(Color(red: 0.96, green: 0.97, blue: 0.99))
        default: return AnyShapeStyle(LinearGradient(colors: [Color(red: 0.04, green: 0.05, blue: 0.10), Color(red: 0.10, green: 0.11, blue: 0.20)], startPoint: .top, endPoint: .bottom))
        }
    }

    private var ringColor: Color {
        snapshot.percent >= snapshot.goal ? GlucoseZone.inRange.color : (snapshot.percent >= snapshot.goal - 20 ? .orange : GlucoseZone.low.color)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name.isEmpty ? "CGMate" : name).font(.headline).foregroundStyle(fg)
                    Text(snapshot.subtitle).font(.caption).foregroundStyle(sub)
                }
                Spacer()
                Image(systemName: "drop.fill").foregroundStyle(accent)
            }
            Spacer(minLength: 0)
            if snapshot.kind == .streak {
                VStack(spacing: 6) {
                    Image(systemName: "flame.fill").font(.system(size: 64)).foregroundStyle(.orange)
                    Text("\(snapshot.streak)").font(.system(size: 96, weight: .bold, design: .rounded)).foregroundStyle(fg)
                    Text(snapshot.streak == 1 ? "day streak" : "day streak").font(.title3.weight(.semibold)).foregroundStyle(sub)
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(snapshot.streakLines, id: \.self) { Text($0).font(.subheadline).foregroundStyle(fg) }
                }
                .frame(maxWidth: .infinity)
            } else {
                ZStack {
                    Circle().stroke(fg.opacity(0.12), lineWidth: 18)
                    Circle()
                        .trim(from: 0, to: CGFloat(min(max(Double(snapshot.percent) / 100, 0), 1)))
                        .stroke(ringColor, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(snapshot.percent)%").font(.system(size: 52, weight: .bold, design: .rounded)).foregroundStyle(fg)
                        Text(snapshot.headline).font(.caption).foregroundStyle(sub)
                    }
                }
                .frame(width: 190, height: 190)
                if let delta = snapshot.delta {
                    Label(delta == 0 ? "Same as before" : "\(abs(delta)) points \(delta > 0 ? "better" : "lower")", systemImage: delta >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(delta >= 0 ? GlucoseZone.inRange.color : .orange)
                }
                Text("Goal \(snapshot.goal)%").font(.caption).foregroundStyle(sub)
                VStack(spacing: 6) {
                    ForEach(Array(snapshot.stats.enumerated()), id: \.offset) { _, item in
                        HStack {
                            Text(item.label).foregroundStyle(sub)
                            Spacer()
                            Text(item.value).fontWeight(.semibold).foregroundStyle(fg)
                        }
                        .font(.subheadline)
                    }
                }
            }
            Spacer(minLength: 0)
            if watermark {
                Text("Made with CGMate").font(.caption2).foregroundStyle(sub)
            }
        }
        .padding(24)
        .frame(width: 360, height: 450)
        .background(background)
    }
}

struct ShareCardSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("shareStyle") private var style = "dark"
    @AppStorage("shareName") private var name = ""
    @AppStorage("shareWatermark") private var watermark = true
    @State var kind: ShareCardKind
    @State private var image: UIImage?

    init(initialKind: ShareCardKind? = nil) {
        let saved = ShareCardKind(rawValue: UserDefaults.standard.string(forKey: "shareDefaultKind") ?? "") ?? .today
        _kind = State(initialValue: initialKind ?? saved)
    }

    private var card: ShareCardView {
        ShareCardView(snapshot: ShareSnapshot.make(kind, model: appModel), style: style, name: name, watermark: watermark, accent: appModel.selectedTheme.color, gradient: appModel.selectedTheme.gradient)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("Card", selection: $kind) {
                    ForEach(ShareCardKind.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                card
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .shadow(radius: 10, y: 4)
                Picker("Style", selection: $style) {
                    Text("Dark").tag("dark")
                    Text("Theme").tag("theme")
                    Text("Light").tag("light")
                }
                .pickerStyle(.segmented)
                if let image {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview("CGMate summary", image: Image(uiImage: image))) {
                        Label("Share Card", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appModel.selectedTheme.color)
                }
                Text("Cards leave out your name unless you add one in Options, Share Cards.")
                    .font(.caption2).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("Share Summary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .task(id: "\(kind.rawValue)-\(style)-\(name)-\(watermark)") { render() }
        }
    }

    @MainActor
    private func render() {
        let renderer = ImageRenderer(content: card.environment(appModel))
        renderer.scale = 3
        image = renderer.uiImage
    }
}

struct ShareCardSettingsView: View {
    @AppStorage("shareStyle") private var style = "dark"
    @AppStorage("shareName") private var name = ""
    @AppStorage("shareWatermark") private var watermark = true
    @AppStorage("shareShowNumbers") private var showNumbers = true
    @AppStorage("shareDefaultKind") private var defaultKind = "today"
    @AppStorage("shareShowStatsButton") private var showStatsButton = true

    var body: some View {
        Form {
            Section {
                Picker("Style", selection: $style) {
                    Text("Dark").tag("dark")
                    Text("Theme gradient").tag("theme")
                    Text("Light").tag("light")
                }
                Picker("Default card", selection: $defaultKind) {
                    ForEach(ShareCardKind.allCases) { Text($0.title).tag($0.rawValue) }
                }
            }
            Section {
                TextField("Name or nickname (optional)", text: $name)
                Toggle("Show glucose numbers", isOn: $showNumbers)
                Toggle("Show \"Made with CGMate\"", isOn: $watermark)
            } footer: {
                Text("Turn off glucose numbers to share only percentages and streaks.")
            }
            Section {
                Toggle("Share button on Statistics", isOn: $showStatsButton)
            }
        }
        .navigationTitle("Share Cards")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }
}
