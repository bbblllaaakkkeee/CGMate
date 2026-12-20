//
//  StatisticsView.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//



import SwiftUI
import Charts

struct StatisticsView: View {
    @Environment(AppModel.self) private var appModel
    var embedded: Bool = false
    @State private var refreshTick = 0
    @State private var selectedDate: Date? = nil
    @State private var selectedHour: Int? = nil
    @State private var reportFile: SharedFile? = nil
    @State private var showShareCard = false
    @AppStorage("shareShowStatsButton") private var shareShowButton = true
    
    // Nearest reading to where you're touching the glucose chart.
    var selectedEntry: GlucoseEntry? {
        guard let selectedDate else { return nil }
        return chartEntries.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }
    
    var chartEntries: [GlucoseEntry] { appModel.stats.chartPoints }
    
    // One day shows a full 12a to 12a axis; longer ranges fit the data.
    var xDomain: ClosedRange<Date> {
        let window = appModel.statsWindow
        if appModel.statsRangeDays == 1 { return window.start...window.end }
        let first = chartEntries.first?.date ?? window.start
        let last = chartEntries.last?.date ?? Date()
        return first...max(last, first.addingTimeInterval(60))
    }
    var mealMarkers: [Treatment] { appModel.stats.mealMarkers }
    var insulinMarkers: [Treatment] { appModel.stats.insulinMarkers }
    var averageGlucose: Int { appModel.stats.average }
    var timeInRangePercent: Int { appModel.stats.timeInRange }
    var highestReading: Int { appModel.stats.highest }
    var lowestReading: Int { appModel.stats.lowest }
    
    var isInitialLoading: Bool {
        appModel.recentEntries.isEmpty && appModel.isLoadingNightscout
    }
    
    var hasNoData: Bool {
        appModel.recentEntries.isEmpty && !appModel.isLoadingNightscout
    }
    
    var yDomain: ClosedRange<Int> {
        let top = max(ChartPrefs.shared.yMax > 0 ? ChartPrefs.shared.yMax : 250, highestReading + 20)
        let bottom = min(40, max(0, lowestReading - 10))
        return bottom...top
    }
    
    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack { content }
        }
    }
    
    private var content: some View {
        ScrollView {
            VStack(spacing: 20) {
                StatsRangeSelector(selectedDays: Binding(
                    get: { appModel.statsRangeDays },
                    set: { newValue in
                        appModel.statsRangeDays = newValue
                        Task {
                            await appModel.loadData()
                        }
                    }
                ))
                
                Text(appModel.rangeTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                if hasNoData {
                    AnimatedEmptyState(
                        icon: "chart.line.uptrend.xyaxis",
                        title: "No Data Yet",
                        message: "Pull down to refresh, or check your data source in Options."
                    )
                    .frame(minHeight: 260)
                } else {
                    WeeklyEndoSnapshotCard()
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatCard(title: "Average", value: GlucoseUnit.string(averageGlucose), unit: GlucoseUnit.label, accentColor: GlucoseZone.zone(for: averageGlucose).color)
                            .homeSection("statsShowAvg")
                        StatCard(title: "Time in Range", value: "\(timeInRangePercent)", unit: "%", accentColor: timeInRangePercent >= 70 ? GlucoseZone.inRange.color : .orange)
                            .homeSection("statsShowTIR")
                        StatCard(title: "Highest", value: GlucoseUnit.string(highestReading), unit: GlucoseUnit.label, accentColor: GlucoseZone.zone(for: highestReading).color)
                            .homeSection("statsShowHigh")
                        StatCard(title: "Lowest", value: GlucoseUnit.string(lowestReading), unit: GlucoseUnit.label, accentColor: GlucoseZone.zone(for: lowestReading).color)
                            .homeSection("statsShowLow")
                    }
                    .redacted(reason: isInitialLoading ? .placeholder : [])
                    
                    HStack {
                        Text("Glucose Trend")
                            .font(.headline)
                        Spacer()
                        HStack(spacing: 12) {
                            HStack(spacing: 4) {
                                Circle().fill(.orange).frame(width: 8, height: 8)
                                Text("Meal").font(.caption2).foregroundStyle(.secondary)
                            }
                            HStack(spacing: 4) {
                                Circle().fill(.blue).frame(width: 8, height: 8)
                                Text("Insulin").font(.caption2).foregroundStyle(.secondary)
                            }
                            HStack(spacing: 4) {
                                Image(systemName: "slider.horizontal.3").font(.caption2).foregroundStyle(Color(red: 0.40, green: 0.45, blue: 0.98))
                                Text("Change").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                    
                    if let picked = selectedEntry {
                        HStack(spacing: 8) {
                            Text("\(GlucoseUnit.string(picked.sgv)) \(GlucoseUnit.label)")
                                .font(.caption.bold())
                                .foregroundStyle(GlucoseZone.zone(for: picked.sgv).color)
                            Text("· \(picked.date.formatted(date: .omitted, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                AskCoach.aboutReading(picked)
                            } label: {
                                Label("Ask Coach", systemImage: "sparkles")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .glassEffect(.regular, in: .capsule)
                    }

                    glucoseChart
                    
                    MealImpactSection()
                    
                    Text("Advanced Metrics")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatCard(title: "Variability (CV)", value: String(format: "%.0f", appModel.coefficientOfVariation), unit: "%")
                            .homeSection("statsShowCV")
                        StatCard(title: "Meals / Day", value: String(format: "%.1f", appModel.mealsLoggedPerDay), unit: "")
                            .homeSection("statsShowMeals")
                        StatCard(title: "Insulin Split", value: appModel.bolusToBasalRatio, unit: "")
                            .homeSection("statsShowSplit")
                        StatCard(title: "Longest Fast", value: appModel.longestFastingGap, unit: "")
                            .homeSection("statsShowFast")
                    }
                    .redacted(reason: isInitialLoading ? .placeholder : [])
                    
                    Text("Average Glucose by Hour")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    
                    hourlyChart
                    
                    HeatmapSection().homeSection("statsShowHeatmap")
                    
                    CompareSection().homeSection("statsShowCompare")
                    
                    FoodReportSection().homeSection("statsShowFoodReport")
                    
                    Text("Ambulatory Glucose Profile")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    
                    AGPChart(entries: appModel.stats.rangeEntries)
                    
                    insightsSection
                    
                }
            }
            .padding()
            .animation(.easeInOut(duration: 0.25), value: hasNoData)
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .refreshable {
            await appModel.loadData()
            refreshTick += 1
        }
        .sensoryFeedback(.success, trigger: refreshTick)
        .navigationTitle("Statistics")
        .toolbar {
            if shareShowButton {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showShareCard = true } label: { Image(systemName: "rectangle.on.rectangle.angled") }
                        .disabled(hasNoData)
                        .accessibilityLabel("Share summary card")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if let url = ReportGenerator.makeReport(appModel: appModel) {
                        reportFile = SharedFile(url: url)
                    }
                } label: {
                    Image(systemName: "doc.richtext")
                }
                .disabled(hasNoData)
                .accessibilityLabel("Export PDF report")
            }
        }
        .sheet(item: $reportFile) { file in
            ShareSheet(items: [file.url])
        }
        .sheet(isPresented: $showShareCard) { ShareCardSheet() }
        .navigationBarTitleDisplayMode(embedded ? .inline : .automatic)
        .task {
            await appModel.loadDataIfStale()
        }
    }
    
    // Therapy changes logged in the Coach tab that fall inside the chart.
    private var changeMarkers: [TherapyChange] {
        guard let first = chartEntries.map(\.date).min(), let last = chartEntries.map(\.date).max() else { return [] }
        return TherapyStore.loadChanges().filter { $0.date >= first && $0.date <= last }
    }

    private var glucoseChart: some View {
        Chart {
            if ChartPrefs.shared.showRange {
                RectangleMark(
                    yStart: .value("Low", GlucoseThresholds.low),
                    yEnd: .value("High", GlucoseThresholds.high)
                )
                .foregroundStyle(GlucoseZone.inRange.color.opacity(0.10))

                RuleMark(y: .value("Low", GlucoseThresholds.low))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .foregroundStyle(GlucoseZone.low.color.opacity(0.7))
                RuleMark(y: .value("High", GlucoseThresholds.high))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .foregroundStyle(GlucoseZone.high.color.opacity(0.7))
            }
            if ChartPrefs.shared.showTarget {
                RuleMark(y: .value("Target", ChartPrefs.shared.target))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .foregroundStyle(GlucoseZone.inRange.color.opacity(0.7))
            }
            
            ForEach(ChartPrefs.shared.showChanges ? changeMarkers : []) { change in
                RuleMark(x: .value("Change", change.date))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [2, 3]))
                    .foregroundStyle(Color(red: 0.40, green: 0.45, blue: 0.98))
            }

            ForEach(chartEntries) { entry in
                AreaMark(
                    x: .value("Time", entry.date),
                    yStart: .value("Base", yDomain.lowerBound),
                    yEnd: .value("Glucose", entry.sgv)
                )
                .interpolationMethod(ChartPrefs.shared.smooth ? .catmullRom : .linear)
                .foregroundStyle(
                    LinearGradient(
                        colors: [appModel.selectedTheme.color.opacity(0.20), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Time", entry.date),
                    y: .value("Glucose", entry.sgv)
                )
                .foregroundStyle(ChartPrefs.shared.lineStyle(theme: appModel.selectedTheme))
                .interpolationMethod(ChartPrefs.shared.smooth ? .catmullRom : .linear)
                .lineStyle(StrokeStyle(lineWidth: ChartPrefs.shared.lineWidth, lineCap: .round, lineJoin: .round))
            }
            
            if ChartPrefs.shared.lineMode == "zones" {
                ForEach(chartEntries) { entry in
                    PointMark(x: .value("Time", entry.date), y: .value("Glucose", entry.sgv))
                        .foregroundStyle(GlucoseZone.zone(for: entry.sgv).color)
                        .symbolSize(18)
                }
            }
            
            ForEach(ChartPrefs.shared.showMeals ? mealMarkers : []) { treatment in
                PointMark(
                    x: .value("Time", treatment.date),
                    y: .value("Glucose", glucoseNear(treatment.date))
                )
                .foregroundStyle(Color(hex: ChartPrefs.shared.mealHex))
                .symbol(.circle)
                .symbolSize(60)
                .annotation(position: .top) {
                    if let carbs = treatment.carbs, ChartPrefs.shared.showLabels {
                        Text("\(Int(carbs))g")
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(.orange.opacity(0.15))
                            .clipShape(Capsule())
                    }
                }
            }
            
            ForEach(ChartPrefs.shared.showInsulin ? insulinMarkers : []) { treatment in
                PointMark(
                    x: .value("Time", treatment.date),
                    y: .value("Glucose", glucoseNear(treatment.date))
                )
                .foregroundStyle(Color(hex: ChartPrefs.shared.insulinHex))
                .symbol(.triangle)
                .symbolSize(50)
                .annotation(position: .bottom) {
                    if let insulin = treatment.insulin, ChartPrefs.shared.showLabels {
                        Text("\(String(format: "%.1f", insulin))u")
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(.blue.opacity(0.15))
                            .clipShape(Capsule())
                    }
                }
            }
            
            if let entry = selectedEntry {
                RuleMark(x: .value("Selected", entry.date))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 1) {
                            Text("\(GlucoseUnit.string(entry.sgv)) \(GlucoseUnit.label)")
                                .font(.caption.bold())
                                .foregroundStyle(GlucoseZone.zone(for: entry.sgv).color)
                            Text(entry.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(6)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    }
                PointMark(x: .value("Time", entry.date), y: .value("Glucose", entry.sgv))
                    .symbolSize(90)
                    .foregroundStyle(GlucoseZone.zone(for: entry.sgv).color)
            }
        }
        .chartXScale(domain: xDomain)
        .chartXSelection(value: $selectedDate)
        .sensoryFeedback(.selection, trigger: selectedEntry?.id)
        .sensoryFeedback(.warning, trigger: selectedEntry.map { GlucoseZone.zone(for: $0.sgv) }) { old, new in
            // A firmer tick when your finger crosses into a high or low reading.
            guard let old, let new else { return false }
            return old != new && new != .inRange
        }
        .chartYScale(domain: yDomain)
        .glucoseYAxis()
        .frame(height: 220)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .padding(.vertical, 8)
        .redacted(reason: isInitialLoading ? .placeholder : [])
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: appModel.statsRangeDays)
    }
    
    private var hourlyChart: some View {
        Chart {
            ForEach(appModel.averageGlucoseByHour, id: \.hour) { data in
                BarMark(
                    x: .value("Hour", data.hour),
                    y: .value("Average", data.average)
                )
                .foregroundStyle(appModel.selectedTheme.gradient)
            }
            
            if let hour = selectedHour, let data = appModel.averageGlucoseByHour.first(where: { $0.hour == hour }) {
                RuleMark(x: .value("Hour", hour))
                    .foregroundStyle(.secondary.opacity(0.4))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 1) {
                            Text("\(GlucoseUnit.string(data.average)) \(GlucoseUnit.label)").font(.caption.bold())
                            Text(hourLabel(hour)).font(.caption2).foregroundStyle(.secondary)
                        }
                        .padding(6)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartXSelection(value: $selectedHour)
        .sensoryFeedback(.selection, trigger: selectedHour)
        .chartXAxis {
            AxisMarks(values: .stride(by: 3)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let hour = value.as(Int.self) {
                        Text(hour == 0 ? "12a" : hour < 12 ? "\(hour)a" : hour == 12 ? "12p" : "\(hour - 12)p")
                            .font(.caption2)
                    }
                }
            }
        }
        .frame(height: 180)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .padding(.vertical, 8)
        .redacted(reason: isInitialLoading ? .placeholder : [])
    }
    
    private func hourLabel(_ hour: Int) -> String {
        hour == 0 ? "12a" : hour < 12 ? "\(hour)a" : hour == 12 ? "12p" : "\(hour - 12)p"
    }
    
    private var insightsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("AI Insights")
                    .font(.headline)
                Spacer()
                Button {
                    Task { await appModel.generateWeeklyInsights() }
                } label: {
                    if appModel.isGeneratingInsights {
                        ProgressView()
                    } else {
                        Label(appModel.weeklyInsightsText.isEmpty ? "Generate" : "Refresh", systemImage: "sparkles")
                            .font(.subheadline)
                    }
                }
                .disabled(appModel.isGeneratingInsights)
            }
            
            if appModel.weeklyInsightsText.isEmpty {
                Text("Get a plain-language read on the last 7 days: which times run high or low and how your meals behave.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(appModel.weeklyInsightsText)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                if let date = appModel.weeklyInsightsDate {
                    Text("Updated \(date.formatted(.relative(presentation: .named)))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .padding(.top, 8)
        .animation(.easeInOut(duration: 0.25), value: appModel.isGeneratingInsights)
    }
    
    
    // Finds the glucose reading closest in time to a treatment, so the marker sits on the actual curve.
    func glucoseNear(_ date: Date) -> Int {
        appModel.stats.glucoseNear(date)
    }
}

struct SingleDayPicker: View {
    @Environment(AppModel.self) private var appModel
    
    var body: some View {
        Picker("Day", selection: Binding(
            get: { appModel.singleDayOffset },
            set: { appModel.singleDayOffset = $0 }
        )) {
            Text("Today").tag(0)
            Text("Yesterday").tag(1)
        }
        .pickerStyle(.segmented)
    }
}

struct StatsRangeSelector: View {
    @Binding var selectedDays: Int
    @Environment(AppModel.self) private var appModel
    @Namespace private var pillNamespace
    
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
            ForEach(StatsRange.allCases, id: \.rawValue) { range in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        selectedDays = range.rawValue
                    }
                } label: {
                    Text(range.shortLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(selectedDays == range.rawValue ? .white : .secondary)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background {
                            if selectedDays == range.rawValue {
                                Capsule()
                                    .fill(appModel.selectedTheme.gradient)
                                    .matchedGeometryEffect(id: "statsRangePill", in: pillNamespace)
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
