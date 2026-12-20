//
//  HomeView.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//



import Charts
import Combine
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var appModel
    @Namespace private var zoomNamespace
    @State private var navigateToNewConversation = false
    @State private var navigateToStatistics = false
    @AppStorage("homeCardOrder") private var cardOrder = ""
    @AppStorage("homeCardSpacing") private var cardSpacing = 12
    @AppStorage("homeStatGMI") private var showGMI = false
    @AppStorage("homeStatLows") private var showLows = false
    @AppStorage("homeStatHigh") private var showHigh = false
    @AppStorage("homeStatLow") private var showLow = false
    @AppStorage("homeStatCV") private var showCV = false
    @State private var hasAppeared = false
    @State private var refreshTick = 0
    private let foregroundRefreshTimer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    private static let relativeTimeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()
    
    var latestReading: GlucoseEntry? { appModel.stats.latest }
    var averageGlucose: Int { appModel.stats.average }
    var timeInRangePercent: Int { appModel.stats.timeInRange }
    var totalCarbs: Double { appModel.stats.carbs }
    var totalInsulin: Double { appModel.stats.insulin }
    
    var isInitialLoading: Bool {
        appModel.recentEntries.isEmpty && appModel.isLoadingNightscout
    }
    
    func relativeTimeString(_ date: Date) -> String {
        Self.relativeTimeFormatter.localizedString(for: date, relativeTo: Date())
    }

    @ViewBuilder
    private func homeSparkline(latest: GlucoseEntry, accentColor: Color) -> some View {
        let cutoff = Date().addingTimeInterval(-4 * 3600)
        let recent = appModel.recentEntries
            .filter { $0.date >= cutoff }
            .sorted { $0.date < $1.date }
        if recent.count >= 2 {
            let minVal = min(GlucoseThresholds.low, (recent.map(\.sgv).min() ?? 70) - 10)
            let maxVal = max(GlucoseThresholds.high, (recent.map(\.sgv).max() ?? 180) + 10)
            Chart {
                RectangleMark(
                    yStart: .value("Low", GlucoseThresholds.low),
                    yEnd: .value("High", GlucoseThresholds.high)
                )
                .foregroundStyle(GlucoseZone.inRange.color.opacity(0.10))

                ForEach(recent, id: \.date) { point in
                    LineMark(
                        x: .value("Time", point.date),
                        y: .value("BG", point.sgv)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                }
                PointMark(
                    x: .value("Latest", latest.date),
                    y: .value("BG", latest.sgv)
                )
                .foregroundStyle(accentColor)
                .symbolSize(26)
            }
            .chartYScale(domain: minVal...maxVal)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(maxWidth: .infinity)
            .frame(height: 76)
        }
    }
    
    var timeInRangeZoneColor: Color {
        switch timeInRangePercent {
        case 70...100: return GlucoseZone.inRange.color
        case 50..<70: return .orange
        default: return GlucoseZone.low.color
        }
    }
    
    var averageZoneColor: Color {
        GlucoseZone.zone(for: averageGlucose).color
    }
    
    private var orderedCards: [HomeCardID] { HomeCardID.ordered(from: cardOrder) }

    @ViewBuilder
    private func cardView(_ card: HomeCardID) -> some View {
        switch card {
        case .ring:
            VStack(spacing: 0) {
                    // Current reading: long-press to jump to Statistics
                    VStack {
                        if let latest = latestReading {
                            let ageMinutes = Int(Date().timeIntervalSince(latest.date) / 60)
                            let isStale = ageMinutes >= 20
                            let zoneColor = isStale ? Color.secondary : GlucoseZone.zone(for: latest.sgv).color

                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                                        Text(GlucoseUnit.string(latest.sgv))
                                            .font(.system(size: 52, weight: .bold, design: .rounded))
                                            .foregroundStyle(zoneColor)
                                            .strikethrough(isStale, color: .secondary)
                                            .monospacedDigit()
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.6)

                                        if !isStale && !appModel.glucoseTrend.isEmpty {
                                            Text(appModel.glucoseTrend)
                                                .font(.title.bold())
                                                .foregroundStyle(zoneColor)
                                        }
                                    }

                                    if isStale {
                                        Label("Stale · \(relativeTimeString(latest.date))", systemImage: "clock.badge.exclamationmark")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.orange)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.orange.opacity(0.15), in: Capsule())
                                    } else {
                                        Text("\(GlucoseUnit.label) · \(relativeTimeString(latest.date))")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .fixedSize(horizontal: true, vertical: false)

                                homeSparkline(latest: latest, accentColor: zoneColor)
                            }
                            .padding(14)
                            .glassEffect(.regular, in: .rect(cornerRadius: 18))
                            .onLongPressGesture {
                                navigateToStatistics = true
                            }
                        } else if isInitialLoading {
                            Circle()
                                .strokeBorder(.secondary.opacity(0.25), lineWidth: 10)
                                .frame(width: 110, height: 110)
                                .frame(height: 135)
                                .redacted(reason: .placeholder)
                        } else {
                            AnimatedEmptyState(
                                icon: "waveform.path.ecg",
                                title: "No data yet",
                                message: "Pull down to refresh, or check your data source in Options."
                            )
                            .frame(height: 135)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .matchedTransitionSource(id: "statsZoom", in: zoomNamespace)
                    .opacity(hasAppeared ? 1 : 0)
                    .offset(y: hasAppeared ? 0 : 10)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.0), value: hasAppeared)
                    
            }
            .homeSection(card.visibilityKey)
        case .summary:
            VStack(spacing: 0) {
                    // Daily AI summary card
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "sparkles")
                                .foregroundStyle(appModel.selectedTheme.color)
                            Text("Yesterday")
                                .font(.subheadline.bold())
                            Spacer()
                            if !appModel.isGeneratingSummary {
                                Button {
                                    Task { await appModel.generateDailySummaryIfNeeded(forceRegenerate: true) }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.pressable)
                                .sensoryFeedback(.impact(weight: .light), trigger: appModel.isGeneratingSummary)
                            }
                        }
                        
                        if appModel.isGeneratingSummary {
                            HStack {
                                Text("Writing your recap")
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                            SkeletonLines(widths: [1.0, 0.9, 0.55])
                                .padding(.top, 2)
                        } else {
                            Text(appModel.dailySummaryText.isEmpty ? "No summary yet." : appModel.dailySummaryText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .contentTransition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .glassEffect(.regular, in: .rect(cornerRadius: 16))
                    .animation(.easeInOut(duration: 0.25), value: appModel.isGeneratingSummary)
                    .opacity(hasAppeared ? 1 : 0)
                    .offset(y: hasAppeared ? 0 : 10)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.05), value: hasAppeared)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(appModel.selectedTheme.color, lineWidth: 2.5)
                            .opacity(appModel.recapHighlight ? 1 : 0)
                            .animation(.easeInOut(duration: 0.4), value: appModel.recapHighlight)
                            .allowsHitTesting(false)
                    }
                    .id("summaryCard")
                    .homeSection("homeShowSummary")
                    
            }
        case .tirGoal:
            VStack(spacing: 0) {
                    TIRGoalCard()
                        .homeSection("homeShowTIRGoal")
                        .opacity(hasAppeared ? 1 : 0)
                        .offset(y: hasAppeared ? 0 : 10)
                        .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.08), value: hasAppeared)
                    
            }
        case .goals:
            GoalsCard()
                .homeSection(card.visibilityKey)
        case .quick:
                    QuickActionsRow()
                    
        case .stats:
            VStack(spacing: 12) {
                    // Range selector
                    HStack {
                        Text("Stats Range")
                            .font(.subheadline.bold())
                        Spacer()
                    }
                    HomeRangeSelector(selectedDays: Binding(
                        get: { appModel.statsRangeDays },
                        set: { newValue in
                            appModel.statsRangeDays = newValue
                            Task { await appModel.loadData() }
                        }
                    ))
                    .opacity(hasAppeared ? 1 : 0)
                    .offset(y: hasAppeared ? 0 : 10)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.1), value: hasAppeared)
                    
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        StatCard(title: "Average", value: GlucoseUnit.string(averageGlucose), unit: GlucoseUnit.label, accentColor: averageZoneColor)
                            .homeSection("homeStatAvg")
                            .opacity(hasAppeared ? 1 : 0)
                            .offset(y: hasAppeared ? 0 : 10)
                            .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.15), value: hasAppeared)
                        StatCard(title: "Time in Range", value: "\(timeInRangePercent)", unit: "%", accentColor: timeInRangeZoneColor)
                            .homeSection("homeStatTIR")
                            .opacity(hasAppeared ? 1 : 0)
                            .offset(y: hasAppeared ? 0 : 10)
                            .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.2), value: hasAppeared)
                        StatCard(title: "Total Carbs", value: String(format: "%.0f", totalCarbs), unit: "g", accentColor: nil)
                            .homeSection("homeStatCarbs")
                            .opacity(hasAppeared ? 1 : 0)
                            .offset(y: hasAppeared ? 0 : 10)
                            .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.25), value: hasAppeared)
                        StatCard(title: "Total Insulin", value: String(format: "%.1f", totalInsulin), unit: "u", accentColor: nil)
                            .homeSection("homeStatInsulin")
                            .opacity(hasAppeared ? 1 : 0)
                            .offset(y: hasAppeared ? 0 : 10)
                            .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.3), value: hasAppeared)
                        if showGMI { StatCard(title: "GMI", value: String(format: "%.1f", appModel.stats.gmi), unit: "%", accentColor: nil) }
                        if showLows { StatCard(title: "Low Episodes", value: "\(LowEpisodes.count(in: appModel.stats.rangeEntries))", unit: "", accentColor: nil) }
                        if showHigh { StatCard(title: "Highest", value: GlucoseUnit.string(appModel.stats.highest), unit: GlucoseUnit.label, accentColor: nil) }
                        if showLow { StatCard(title: "Lowest", value: GlucoseUnit.string(appModel.stats.lowest), unit: GlucoseUnit.label, accentColor: nil) }
                        if showCV { StatCard(title: "Variability", value: String(format: "%.0f", appModel.coefficientOfVariation), unit: "%", accentColor: nil) }
                    }
                    .redacted(reason: isInitialLoading ? .placeholder : [])
                    
            }
            .homeSection(card.visibilityKey)
        case .conversation:
                    // Start conversation button
                    Button {
                        appModel.startNewConversation()
                        navigateToNewConversation = true
                    } label: {
                        HStack {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                            Text("Start a Conversation")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .foregroundStyle(.white)
                        .glassEffect(.regular.tint(appModel.selectedTheme.color).interactive(), in: .rect(cornerRadius: 16))
                    }
                    .matchedTransitionSource(id: "conversationZoom", in: zoomNamespace)
                    .sensoryFeedback(.impact(weight: .light), trigger: navigateToNewConversation)
                    .opacity(hasAppeared ? 1 : 0)
                    .offset(y: hasAppeared ? 0 : 10)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.35), value: hasAppeared)
                .homeSection(card.visibilityKey)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: CGFloat(cardSpacing)) {
                    DataStatusBanner()
                    HypoRescueCard()
                    PreBolusCountdownCard()
                    MealCheckInCard()
                    ForEach(orderedCards) { card in
                        cardView(card)
                    }
                    SiteSensorTrackerCard()
                    QuickActivityChipsRow()
                }
                .padding(.horizontal)
                .padding(.top, 4)
                .padding(.bottom, 12)
            }
            .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
            .navigationDestination(isPresented: $navigateToNewConversation) {
                MessagesView(conversationID: appModel.activeConversationID ?? UUID())
                    .navigationTransition(.zoom(sourceID: "conversationZoom", in: zoomNamespace))
            }
            .navigationDestination(isPresented: $navigateToStatistics) {
                StatisticsView(embedded: true)
                    .navigationTransition(.zoom(sourceID: "statsZoom", in: zoomNamespace))
            }
            .refreshable {
                await appModel.loadData()
                refreshTick += 1
            }
            .sensoryFeedback(.success, trigger: refreshTick)
            .sensoryFeedback(.selection, trigger: navigateToStatistics)
            .navigationTitle("CGMate")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                hasAppeared = true
                await appModel.loadDataIfStale()
                await appModel.generateDailySummaryIfNeeded()
            }
            .onReceive(foregroundRefreshTimer) { _ in
                Task { await appModel.loadDataIfStale(maxAge: 55) }
            }
            .onChange(of: appModel.recapHighlight) { _, isOn in
                if isOn {
                    withAnimation(.snappy) { proxy.scrollTo("summaryCard", anchor: .top) }
                }
            }
            }
        }
    }
}

struct HomeRangeSelector: View {
    @Binding var selectedDays: Int
    @Environment(AppModel.self) private var appModel
    @Namespace private var pillNamespace
    
    let options: [(label: String, days: Int)] = [
        ("1D", 1), ("3D", 3), ("7D", 7), ("14D", 14), ("30D", 30), ("60D", 60), ("90D", 90)
    ]
    
    var body: some View {
        VStack(spacing: 8) {
            pills
            if selectedDays == 1 {
                SingleDayPicker()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.snappy, value: selectedDays)
    }
    
    private var pills: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.days) { option in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        selectedDays = option.days
                    }
                } label: {
                    Text(option.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(selectedDays == option.days ? .white : .secondary)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background {
                            if selectedDays == option.days {
                                Capsule()
                                    .fill(appModel.selectedTheme.gradient)
                                    .matchedGeometryEffect(id: "rangePill", in: pillNamespace)
                            }
                        }
                }
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(Color(red: 0.07, green: 0.08, blue: 0.14))
        )
        .sensoryFeedback(.selection, trigger: selectedDays)
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let unit: String
    var accentColor: Color? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let accentColor {
                    Circle()
                        .fill(accentColor)
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(value)
                    .font(.title3.bold())
                    .foregroundStyle(accentColor ?? .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(accentColor?.opacity(0.4) ?? .clear, lineWidth: 1.5)
        )
        .animation(.snappy, value: value)
    }
}
