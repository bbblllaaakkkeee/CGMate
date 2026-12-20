//
//  AGPChart.swift
//  CGMate
//
//  Ambulatory Glucose Profile: median and percentile bands by time of day.
//

import SwiftUI
import Charts

struct AGPBin: Identifiable {
    let id: Int
    let hour: Double
    let p5: Double
    let p25: Double
    let p50: Double
    let p75: Double
    let p95: Double
}

struct AGPChart: View {
    @Environment(AppModel.self) private var appModel
    let entries: [GlucoseEntry]

    private var spanDays: Double {
        guard let first = entries.map(\.date).min(), let last = entries.map(\.date).max() else { return 0 }
        return last.timeIntervalSince(first) / 86_400
    }

    private var bins: [AGPBin] {
        let calendar = Calendar.current
        var buckets = [[Int]](repeating: [], count: 48)
        for entry in entries {
            let parts = calendar.dateComponents([.hour, .minute], from: entry.date)
            let index = ((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) / 30
            buckets[min(max(index, 0), 47)].append(entry.sgv)
        }
        func percentile(_ sorted: [Int], _ p: Double) -> Double {
            let position = p * Double(sorted.count - 1)
            let low = Int(position.rounded(.down))
            let high = Int(position.rounded(.up))
            return Double(sorted[low]) + (Double(sorted[high]) - Double(sorted[low])) * (position - Double(low))
        }
        return buckets.enumerated().compactMap { index, values -> AGPBin? in
            guard values.count >= 5 else { return nil }
            let sorted = values.sorted()
            return AGPBin(
                id: index,
                hour: Double(index) / 2,
                p5: percentile(sorted, 0.05),
                p25: percentile(sorted, 0.25),
                p50: percentile(sorted, 0.50),
                p75: percentile(sorted, 0.75),
                p95: percentile(sorted, 0.95)
            )
        }
    }

    var body: some View {
        let data = bins
        VStack(alignment: .leading, spacing: 6) {
            if spanDays < 3 || data.count < 12 {
                Text("The AGP needs at least 3 days of readings. Pick 7D or longer above.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .center)
            } else {
                Chart {
                    RuleMark(y: .value("Low", GlucoseThresholds.low))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(GlucoseZone.low.color.opacity(0.7))
                    RuleMark(y: .value("High", GlucoseThresholds.high))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(GlucoseZone.high.color.opacity(0.7))
                    ForEach(data) { bin in
                        AreaMark(
                            x: .value("Hour", bin.hour),
                            yStart: .value("5th", bin.p5),
                            yEnd: .value("95th", bin.p95),
                            series: .value("Band", "outer")
                        )
                        .foregroundStyle(appModel.selectedTheme.color.opacity(0.15))
                        .interpolationMethod(.catmullRom)
                    }
                    ForEach(data) { bin in
                        AreaMark(
                            x: .value("Hour", bin.hour),
                            yStart: .value("25th", bin.p25),
                            yEnd: .value("75th", bin.p75),
                            series: .value("Band", "inner")
                        )
                        .foregroundStyle(appModel.selectedTheme.color.opacity(0.35))
                        .interpolationMethod(.catmullRom)
                    }
                    ForEach(data) { bin in
                        LineMark(
                            x: .value("Hour", bin.hour),
                            y: .value("Median", bin.p50),
                            series: .value("Band", "median")
                        )
                        .foregroundStyle(Color.primary)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                        .interpolationMethod(.catmullRom)
                    }
                }
                .chartXScale(domain: 0...24)
                .chartYScale(domain: 40...300)
                .glucoseYAxis()
                .chartXAxis {
                    AxisMarks(values: .stride(by: 3)) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let hour = value.as(Int.self) {
                                Text(hour == 0 || hour == 24 ? "12a" : hour < 12 ? "\(hour)a" : hour == 12 ? "12p" : "\(hour - 12)p")
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .frame(height: 220)
                .glassEffect(.regular, in: .rect(cornerRadius: 14))

                Text("Line is your median. Dark band is the middle 50% of readings, light band the middle 90%. Look for the times of day where the band dips below 70 or rises above 180.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}
