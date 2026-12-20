//
//  GlucoseHeatmap.swift
//  CGMate
//
//  Time-of-day heatmap: when you usually run high, low or steady.
//

import SwiftUI

enum HeatmapColors {
    static func blend(_ a: Color, _ b: Color, _ t: Double) -> Color {
        let t = min(max(t, 0), 1)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        UIColor(a).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(b).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(red: Double(r1 + (r2 - r1) * CGFloat(t)),
                     green: Double(g1 + (g2 - g1) * CGFloat(t)),
                     blue: Double(b1 + (b2 - b1) * CGFloat(t)))
    }

    // Average glucose: low color below range, mid color in range, high color above, blended near the edges.
    static func average(_ value: Double) -> Color {
        let low = Double(GlucoseThresholds.low)
        let high = Double(GlucoseThresholds.high)
        let lowC = GlucoseZone.low.color, midC = GlucoseZone.inRange.color, highC = GlucoseZone.high.color
        let band = 20.0
        if value < low - band { return lowC }
        if value < low + band { return blend(lowC, midC, (value - (low - band)) / (2 * band)) }
        if value <= high - band { return midC }
        if value <= high + band { return blend(midC, highC, (value - (high - band)) / (2 * band)) }
        return highC
    }
}

struct HeatmapSection: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("heatmapMode") private var mode = "weekday"
    @AppStorage("heatmapBlockHours") private var blockHours = 1
    @AppStorage("heatmapMetric") private var metric = "average"
    @AppStorage("heatmapShowValues") private var showValues = false

    private struct Cell {
        var value: Double?
        var count: Int
    }

    private let weekdayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    @State private var picked: String?

    private var entries: [GlucoseEntry] { appModel.stats.rangeEntries }
    private var block: Int { [1, 2, 3, 4, 6].contains(blockHours) ? blockHours : 1 }
    private var columns: Int { 24 / block }

    private var rowKeys: [(label: String, key: Int)] {
        let cal = Calendar.current
        if mode == "weekday" {
            return (0..<7).map { (weekdayNames[$0], $0) }
        }
        let days = Set(entries.map { cal.startOfDay(for: $0.date) }).sorted(by: >).prefix(14)
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return days.map { (f.string(from: $0), Int($0.timeIntervalSince1970)) }
    }

    private var grid: [Int: [Int: Cell]] {
        let cal = Calendar.current
        var buckets: [Int: [Int: [Int]]] = [:]
        for entry in entries {
            let hour = cal.component(.hour, from: entry.date)
            let col = hour / block
            let row: Int
            if mode == "weekday" {
                row = cal.component(.weekday, from: entry.date) - 1
            } else {
                row = Int(cal.startOfDay(for: entry.date).timeIntervalSince1970)
            }
            buckets[row, default: [:]][col, default: []].append(entry.sgv)
        }
        var result: [Int: [Int: Cell]] = [:]
        let low = GlucoseThresholds.low, high = GlucoseThresholds.high
        for (row, cols) in buckets {
            for (col, values) in cols {
                guard values.count >= 2 else { continue }
                let value: Double
                switch metric {
                case "high": value = Double(values.filter { $0 > high }.count) / Double(values.count) * 100
                case "low": value = Double(values.filter { $0 < low }.count) / Double(values.count) * 100
                default: value = Double(values.reduce(0, +)) / Double(values.count)
                }
                result[row, default: [:]][col] = Cell(value: value, count: values.count)
            }
        }
        return result
    }

    private func color(_ value: Double) -> Color {
        switch metric {
        case "high": return GlucoseZone.high.color.opacity(0.10 + 0.90 * min(value / 50, 1))
        case "low": return GlucoseZone.low.color.opacity(0.10 + 0.90 * min(value / 25, 1))
        default: return HeatmapColors.average(value)
        }
    }

    private func valueText(_ value: Double) -> String {
        metric == "average" ? GlucoseUnit.string(value) : "\(Int(value.rounded()))%"
    }

    private func hourLabel(_ col: Int) -> String {
        let h = col * block
        if h == 0 { return "12a" }
        if h < 12 { return "\(h)a" }
        if h == 12 { return "12p" }
        return "\(h - 12)p"
    }

    // Hours of day (across all rows) with the highest and lowest average.
    private var insight: String? {
        guard metric == "average" else { return nil }
        let cal = Calendar.current
        var byBlock: [Int: [Int]] = [:]
        for e in entries { byBlock[cal.component(.hour, from: e.date) / block, default: []].append(e.sgv) }
        let avgs = byBlock.filter { $0.value.count >= 6 }.mapValues { Double($0.reduce(0, +)) / Double($0.count) }
        guard let hi = avgs.max(by: { $0.value < $1.value }), let lo = avgs.min(by: { $0.value < $1.value }), hi.key != lo.key else { return nil }
        return "Runs highest around \(hourLabel(hi.key)) (\(GlucoseUnit.string(hi.value))) and lowest around \(hourLabel(lo.key)) (\(GlucoseUnit.string(lo.value)))."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Time-of-Day Heatmap").font(.headline)
                Spacer()
                Menu {
                    Picker("Show", selection: $metric) {
                        Text("Average glucose").tag("average")
                        Text("Time above range").tag("high")
                        Text("Time below range").tag("low")
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
            }
            Picker("Rows", selection: $mode) {
                Text("By weekday").tag("weekday")
                Text("By day").tag("days")
            }
            .pickerStyle(.segmented)

            if entries.count < 30 {
                Text("Not enough readings in this range yet.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                let data = grid
                VStack(spacing: 2) {
                    HStack(spacing: 2) {
                        Text("").frame(width: 34)
                        ForEach(0..<columns, id: \.self) { col in
                            Text(((col * block) % 6 == 0) ? hourLabel(col) : "")
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .lineLimit(1)
                                .fixedSize()
                                .frame(maxWidth: .infinity)
                        }
                    }
                    ForEach(rowKeys, id: \.key) { row in
                        HStack(spacing: 2) {
                            Text(row.label)
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                                .frame(width: 34, alignment: .leading)
                            ForEach(0..<columns, id: \.self) { col in
                                cell(data[row.key]?[col], row: row.label, col: col)
                            }
                        }
                    }
                }
                if let picked {
                    Text(picked).font(.caption.weight(.semibold))
                } else if let insight {
                    Text(insight).font(.caption).foregroundStyle(.secondary)
                }
                legend
            }
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private func cell(_ cell: Cell?, row: String, col: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3)
        if let cell, let value = cell.value {
            shape
                .fill(color(value))
                .frame(height: 22)
                .frame(maxWidth: .infinity)
                .overlay {
                    if showValues && columns <= 12 {
                        Text(metric == "average" ? (GlucoseUnit.isMmol ? String(format: "%.0f", value / 18.0182) : "\(Int(value))") : "\(Int(value))")
                            .font(.system(size: 8, weight: .semibold)).foregroundStyle(.white)
                    }
                }
                .onTapGesture {
                    let end = (col + 1) * block
                    picked = "\(row) \(hourLabel(col))–\(hourLabel(end % 24)): \(valueText(value)) (\(cell.count) readings)"
                }
        } else {
            shape.fill(.secondary.opacity(0.12)).frame(height: 22).frame(maxWidth: .infinity)
        }
    }

    private var legend: some View {
        HStack(spacing: 6) {
            switch metric {
            case "high":
                Circle().fill(GlucoseZone.high.color).frame(width: 8, height: 8)
                Text("Darker = more time above \(GlucoseUnit.string(GlucoseThresholds.high))")
            case "low":
                Circle().fill(GlucoseZone.low.color).frame(width: 8, height: 8)
                Text("Darker = more time below \(GlucoseUnit.string(GlucoseThresholds.low))")
            default:
                Circle().fill(GlucoseZone.low.color).frame(width: 8, height: 8); Text("Low")
                Circle().fill(GlucoseZone.inRange.color).frame(width: 8, height: 8); Text("In range")
                Circle().fill(GlucoseZone.high.color).frame(width: 8, height: 8); Text("High")
            }
            Spacer()
            Text("Tap a square for details")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}
