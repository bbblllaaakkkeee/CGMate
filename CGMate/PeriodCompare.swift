//
//  PeriodCompare.swift
//  CGMate
//
//  Compare one period of glucose with the one before it (this week vs last week, and so on).
//

import SwiftUI
import Charts

struct PeriodStats {
    var readings = 0
    var average = 0.0
    var timeInRange = 0.0
    var timeLow = 0.0
    var timeHigh = 0.0
    var cv = 0.0
    var lows = 0
    var carbsPerDay = 0.0
    var insulinPerDay = 0.0
    var hourly: [Int: Double] = [:]

    var gmi: Double { 3.31 + 0.02392 * average }

    static func compute(entries: [GlucoseEntry], treatments: [Treatment], days: Double) -> PeriodStats {
        var s = PeriodStats()
        guard !entries.isEmpty else { return s }
        let values = entries.map { Double($0.sgv) }
        let low = Double(GlucoseThresholds.low), high = Double(GlucoseThresholds.high)
        s.readings = values.count
        s.average = values.reduce(0, +) / Double(values.count)
        s.timeInRange = Double(values.filter { $0 >= low && $0 <= high }.count) / Double(values.count) * 100
        s.timeLow = Double(values.filter { $0 < low }.count) / Double(values.count) * 100
        s.timeHigh = Double(values.filter { $0 > high }.count) / Double(values.count) * 100
        let variance = values.map { pow($0 - s.average, 2) }.reduce(0, +) / Double(values.count)
        s.cv = s.average > 0 ? sqrt(variance) / s.average * 100 : 0
        s.lows = LowEpisodes.count(in: entries)
        s.carbsPerDay = treatments.compactMap(\.carbs).reduce(0, +) / max(days, 1)
        s.insulinPerDay = treatments.compactMap(\.insulin).reduce(0, +) / max(days, 1)
        let cal = Calendar.current
        var buckets: [Int: [Double]] = [:]
        for e in entries { buckets[cal.component(.hour, from: e.date), default: []].append(Double(e.sgv)) }
        s.hourly = buckets.mapValues { $0.reduce(0, +) / Double($0.count) }
        return s
    }
}

struct CompareSection: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("compareDays") private var days = 7
    @AppStorage("compareShowChart") private var showChart = true
    @AppStorage("compareShowCarbs") private var showCarbs = true
    @AppStorage("compareShowGMI") private var showGMI = true
    @AppStorage("compareShowCV") private var showCV = true

    private var window: (current: ClosedRange<Date>, previous: ClosedRange<Date>) {
        let cal = Calendar.current
        let now = Date()
        if days == 1 {
            let today = cal.startOfDay(for: now)
            let yesterday = cal.date(byAdding: .day, value: -1, to: today) ?? today
            // Today so far vs the same hours yesterday.
            let elapsed = now.timeIntervalSince(today)
            return (today...now, yesterday...yesterday.addingTimeInterval(elapsed))
        }
        let span = TimeInterval(days) * 86_400
        return (now.addingTimeInterval(-span)...now, now.addingTimeInterval(-2 * span)...now.addingTimeInterval(-span))
    }

    private var hasEnoughHistory: Bool {
        guard let oldest = appModel.recentEntries.map(\.date).min() else { return false }
        return oldest <= window.previous.lowerBound.addingTimeInterval(86_400)
    }

    private var current: PeriodStats {
        let w = window.current
        return PeriodStats.compute(
            entries: appModel.recentEntries.filter { w.contains($0.date) },
            treatments: appModel.recentTreatments.filter { w.contains($0.date) },
            days: days == 1 ? 1 : Double(days))
    }

    private var previous: PeriodStats {
        let w = window.previous
        return PeriodStats.compute(
            entries: appModel.recentEntries.filter { w.contains($0.date) },
            treatments: appModel.recentTreatments.filter { w.contains($0.date) },
            days: days == 1 ? 1 : Double(days))
    }

    private var currentLabel: String { days == 1 ? "Today" : "Last \(days)d" }
    private var previousLabel: String { days == 1 ? "Yesterday" : "Prior \(days)d" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Compare Over Time").font(.headline)
                Spacer()
                Picker("Period", selection: $days) {
                    Text("Today vs yesterday").tag(1)
                    Text("7 days vs prior 7").tag(7)
                    Text("14 days vs prior 14").tag(14)
                    Text("30 days vs prior 30").tag(30)
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
            if !hasEnoughHistory {
                Text("Not enough history loaded for this comparison. Pick a longer range at the top of Statistics (\(days <= 7 ? "14D" : days <= 14 ? "30D" : "60D") or more) and pull to refresh.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                let cur = current, prev = previous
                VStack(spacing: 6) {
                    header
                    row("Average", prev: GlucoseUnit.string(prev.average), cur: GlucoseUnit.string(cur.average), delta: cur.average - prev.average, better: nil, format: { GlucoseUnit.isMmol ? String(format: "%+.1f", $0 / 18.0182) : String(format: "%+.0f", $0) })
                    row("In range", prev: pct(prev.timeInRange), cur: pct(cur.timeInRange), delta: cur.timeInRange - prev.timeInRange, better: true, format: { String(format: "%+.0f pts", $0) })
                    row("Below range", prev: pct(prev.timeLow), cur: pct(cur.timeLow), delta: cur.timeLow - prev.timeLow, better: false, format: { String(format: "%+.0f pts", $0) })
                    row("Above range", prev: pct(prev.timeHigh), cur: pct(cur.timeHigh), delta: cur.timeHigh - prev.timeHigh, better: false, format: { String(format: "%+.0f pts", $0) })
                    row("Low episodes", prev: "\(prev.lows)", cur: "\(cur.lows)", delta: Double(cur.lows - prev.lows), better: false, format: { String(format: "%+.0f", $0) })
                    if showCV {
                        row("Variability", prev: pct(prev.cv), cur: pct(cur.cv), delta: cur.cv - prev.cv, better: false, format: { String(format: "%+.0f pts", $0) })
                    }
                    if showGMI {
                        row("GMI", prev: String(format: "%.1f%%", prev.gmi), cur: String(format: "%.1f%%", cur.gmi), delta: cur.gmi - prev.gmi, better: false, format: { String(format: "%+.1f", $0) })
                    }
                    if showCarbs {
                        row("Carbs / day", prev: "\(Int(prev.carbsPerDay.rounded())) g", cur: "\(Int(cur.carbsPerDay.rounded())) g", delta: cur.carbsPerDay - prev.carbsPerDay, better: nil, format: { String(format: "%+.0f g", $0) })
                    }
                }
                if showChart { chart(cur: cur, prev: prev) }
                Text(summaryLine(cur: cur, prev: prev))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }

    private func pct(_ v: Double) -> String { "\(Int(v.rounded()))%" }

    private var header: some View {
        HStack {
            Text("").frame(maxWidth: .infinity, alignment: .leading)
            Text(previousLabel).frame(width: 68, alignment: .trailing)
            Text(currentLabel).frame(width: 68, alignment: .trailing)
            Text("Change").frame(width: 70, alignment: .trailing)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    private func row(_ title: String, prev: String, cur: String, delta: Double, better higherIsBetter: Bool?, format: (Double) -> String) -> some View {
        let tint: Color
        if let higherIsBetter, abs(delta) >= 0.5 {
            tint = (delta > 0) == higherIsBetter ? .green : .orange
        } else {
            tint = .secondary
        }
        return HStack {
            Text(title).font(.caption).frame(maxWidth: .infinity, alignment: .leading)
            Text(prev).font(.caption).foregroundStyle(.secondary).frame(width: 68, alignment: .trailing)
            Text(cur).font(.caption.weight(.semibold)).frame(width: 68, alignment: .trailing)
            Text(format(delta)).font(.caption.weight(.semibold)).foregroundStyle(tint).frame(width: 70, alignment: .trailing)
        }
    }

    private func chart(cur: PeriodStats, prev: PeriodStats) -> some View {
        Chart {
            ForEach(prev.hourly.keys.sorted(), id: \.self) { hour in
                LineMark(x: .value("Hour", hour), y: .value("Glucose", prev.hourly[hour] ?? 0), series: .value("Period", previousLabel))
                    .foregroundStyle(by: .value("Period", previousLabel))
                    .interpolationMethod(.catmullRom)
            }
            ForEach(cur.hourly.keys.sorted(), id: \.self) { hour in
                LineMark(x: .value("Hour", hour), y: .value("Glucose", cur.hourly[hour] ?? 0), series: .value("Period", currentLabel))
                    .foregroundStyle(by: .value("Period", currentLabel))
                    .interpolationMethod(.catmullRom)
            }
        }
        .chartForegroundStyleScale([previousLabel: Color.gray, currentLabel: appModel.selectedTheme.color])
        .chartXScale(domain: 0...23)
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18]) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let h = value.as(Int.self) { Text(h == 0 ? "12a" : h < 12 ? "\(h)a" : h == 12 ? "12p" : "\(h - 12)p").font(.caption2) }
                }
            }
        }
        .glucoseYAxis()
        .frame(height: 150)
    }

    private func summaryLine(cur: PeriodStats, prev: PeriodStats) -> String {
        let d = cur.timeInRange - prev.timeInRange
        if abs(d) < 1 { return "Time in range is about the same as the \(previousLabel.lowercased()) period." }
        return "Time in range is \(d > 0 ? "up" : "down") \(Int(abs(d).rounded())) points compared with the \(previousLabel.lowercased()) period."
    }
}
