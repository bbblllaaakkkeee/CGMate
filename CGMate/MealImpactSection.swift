//
//  MealImpactSection.swift
//  CGMate
//
//  "Meal Impact" cards for the Statistics tab: each logged meal with the glucose curve around it.
//

import SwiftUI
import Charts

struct MealImpactSection: View {
    @Environment(AppModel.self) private var appModel
    @State private var impacts: [MealImpact] = []
    @State private var showAll = false

    private var visible: [MealImpact] {
        showAll ? impacts : Array(impacts.prefix(4))
    }

    private var averageRise: Int {
        guard !impacts.isEmpty else { return 0 }
        return impacts.map(\.rise).reduce(0, +) / impacts.count
    }

    private var averagePeakMinutes: Int {
        guard !impacts.isEmpty else { return 0 }
        return impacts.map(\.minutesToPeak).reduce(0, +) / impacts.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Meal Impact")
                .font(.headline)
                .padding(.top, 8)

            if impacts.isEmpty {
                Text("Log a meal with carbs and let the next 3 hours of readings come in. Your meals will show up here with their glucose curve.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 12) {
                    StatCard(title: "Avg rise", value: GlucoseUnit.signed(averageRise), unit: GlucoseUnit.label)
                    StatCard(title: "Avg time to peak", value: "\(averagePeakMinutes)", unit: "min")
                }

                ForEach(visible) { impact in
                    MealImpactCard(impact: impact)
                }

                if impacts.count > 4 {
                    Button(showAll ? "Show fewer" : "Show all \(impacts.count) meals") {
                        withAnimation(.snappy) { showAll.toggle() }
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: "\(appModel.recentEntries.count)-\(appModel.stats.rangeTreatments.count)-\(appModel.statsRangeDays)-\(appModel.singleDayOffset)") {
            // Meals come from the selected range; readings stay unfiltered so the 3 hours after a meal are included.
            let cutoff = Date().addingTimeInterval(-30 * 24 * 3600)
            impacts = MealImpact.compute(
                entries: appModel.recentEntries.filter { $0.date >= cutoff.addingTimeInterval(-3600) },
                treatments: appModel.stats.rangeTreatments.filter { $0.date >= cutoff }
            )
        }
    }
}

struct MealImpactCard: View {
    let impact: MealImpact

    private var verdict: (text: String, color: Color) {
        if impact.stayedInRange { return ("Stayed in range", GlucoseZone.inRange.color) }
        if let back = impact.minutesToReturn { return ("Back in range at \(back) min", .orange) }
        return ("Still high at 3 h", GlucoseZone.high.color)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(Int(impact.carbs))g carbs")
                    .font(.subheadline.bold())
                if impact.insulin > 0 {
                    Text("\(String(format: "%.1f", impact.insulin))u")
                        .font(.caption)
                        .foregroundStyle(.blue)
                }
                Spacer()
                Text(impact.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Chart {
                RuleMark(y: .value("Low", GlucoseThresholds.low))
                    .lineStyle(StrokeStyle(lineWidth: 0.5, dash: [4, 3]))
                    .foregroundStyle(GlucoseZone.low.color.opacity(0.6))
                RuleMark(y: .value("High", GlucoseThresholds.high))
                    .lineStyle(StrokeStyle(lineWidth: 0.5, dash: [4, 3]))
                    .foregroundStyle(GlucoseZone.high.color.opacity(0.6))
                RuleMark(x: .value("Meal", 0))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(.orange.opacity(0.8))

                ForEach(impact.points) { point in
                    LineMark(
                        x: .value("Minutes", point.minutes),
                        y: .value("Glucose", point.sgv)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(.primary.opacity(0.85))
                }

                PointMark(
                    x: .value("Minutes", impact.minutesToPeak),
                    y: .value("Glucose", impact.peak)
                )
                .symbolSize(50)
                .foregroundStyle(impact.stayedInRange ? GlucoseZone.inRange.color : GlucoseZone.high.color)
            }
            .chartXScale(domain: -30...180)
            .chartYScale(domain: min(60, impact.points.map(\.sgv).min() ?? 60)...max(220, impact.peak + 10))
            .glucoseYAxis()
            .chartXAxis {
                AxisMarks(values: [0, 60, 120, 180]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let minutes = value.as(Int.self) {
                            Text(minutes == 0 ? "Meal" : "+\(minutes / 60)h").font(.caption2)
                        }
                    }
                }
            }
            .frame(height: 110)

            HStack {
                Label("\(GlucoseUnit.string(impact.baseline)) → \(GlucoseUnit.string(impact.peak))", systemImage: "arrow.up.right")
                    .font(.caption)
                Text("(\(GlucoseUnit.signed(impact.rise)))")
                    .font(.caption.bold())
                Text("peak at \(impact.minutesToPeak) min")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(verdict.text)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(verdict.color)
            }
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }
}
