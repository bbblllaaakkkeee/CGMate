//
//  Glucose.swift
//  CGMate
//
//  Created by Blake K on 10/9/26.
//



import Foundation

struct GlucoseStats {
    var latest: GlucoseEntry? = nil
    var trend: String = "→"
    var average: Int = 0
    var timeInRange: Int = 0
    var highest: Int = 0
    var lowest: Int = 0
    var cv: Double = 0
    var gmi: Double = 0
    var carbs: Double = 0
    var insulin: Double = 0
    var mealsPerDay: Double = 0
    var longestFast: String = "N/A"
    var bolusBasalSplit: String = "N/A"
    var hourly: [(hour: Int, average: Int)] = (0..<24).map { (hour: $0, average: 0) }
    var rangeEntries: [GlucoseEntry] = []
    var chartPoints: [GlucoseEntry] = []
    var rangeTreatments: [Treatment] = []
    var mealMarkers: [Treatment] = []
    var insulinMarkers: [Treatment] = []

    static var empty: GlucoseStats { GlucoseStats() }

    static func compute(entries: [GlucoseEntry], treatments: [Treatment], rangeDays: Int, now: Date = Date(), windowStart: Date? = nil, windowEnd: Date? = nil) -> GlucoseStats {
        var s = GlucoseStats()
        let cal = Calendar.current
        let cutoff = windowStart ?? (cal.date(byAdding: .day, value: -rangeDays, to: now) ?? now)
        let upper = windowEnd ?? Date.distantFuture

        var allSorted: [GlucoseEntry] = []
        allSorted.reserveCapacity(entries.count)
        for e in entries.sorted(by: { $0.date < $1.date }) {
            if let last = allSorted.last, last.date == e.date { continue }
            allSorted.append(e)
        }

        s.latest = allSorted.last
        if allSorted.count >= 2 {
            let diff = allSorted[allSorted.count - 1].sgv - allSorted[allSorted.count - 2].sgv
            switch diff {
            case ..<(-15): s.trend = "↓"
            case -15..<(-5): s.trend = "↘"
            case -5...5: s.trend = "→"
            case 5..<15: s.trend = "↗"
            default: s.trend = "↑"
            }
        }

        let ranged = allSorted.filter { $0.date >= cutoff && $0.date < upper }
        s.rangeEntries = ranged

        if !ranged.isEmpty {
            let values = ranged.map { Double($0.sgv) }
            let mean = values.reduce(0, +) / Double(values.count)
            s.average = Int(mean)
            s.gmi = 3.31 + 0.02392 * mean
            s.highest = ranged.map { $0.sgv }.max() ?? 0
            s.lowest = ranged.map { $0.sgv }.min() ?? 0
            let inRange = ranged.filter { $0.sgv >= GlucoseThresholds.low && $0.sgv <= GlucoseThresholds.high }.count
            s.timeInRange = Int((Double(inRange) / Double(ranged.count)) * 100)
            if ranged.count > 1, mean > 0 {
                let variance = values.reduce(0) { $0 + pow($1 - mean, 2) } / Double(values.count)
                s.cv = (sqrt(variance) / mean) * 100
            }

            var sums = [Int](repeating: 0, count: 24)
            var counts = [Int](repeating: 0, count: 24)
            for e in ranged {
                let h = cal.component(.hour, from: e.date)
                sums[h] += e.sgv
                counts[h] += 1
            }
            s.hourly = (0..<24).map { (hour: $0, average: counts[$0] == 0 ? 0 : sums[$0] / counts[$0]) }
        }

        let bucket: TimeInterval = rangeDays <= 3 ? 0 : rangeDays <= 7 ? 900 : rangeDays <= 30 ? 3600 : 7200
        if bucket == 0 {
            s.chartPoints = ranged
        } else {
            var out: [GlucoseEntry] = []
            var currentKey = Int.min
            var sum = 0
            var n = 0
            var firstDate = now
            for e in ranged {
                let key = Int(e.date.timeIntervalSince1970 / bucket)
                if key != currentKey {
                    if n > 0 { out.append(GlucoseEntry(sgv: sum / n, date: firstDate)) }
                    currentKey = key
                    sum = 0
                    n = 0
                    firstDate = e.date
                }
                sum += e.sgv
                n += 1
            }
            if n > 0 { out.append(GlucoseEntry(sgv: sum / n, date: firstDate)) }
            s.chartPoints = out
        }

        let rangedT = treatments.filter { $0.date >= cutoff && $0.date < upper }
        s.rangeTreatments = rangedT
        s.carbs = rangedT.reduce(0) { $0 + ($1.carbs ?? 0) }
        s.insulin = rangedT.reduce(0) { $0 + ($1.insulin ?? 0) }
        s.mealMarkers = rangedT.filter { ($0.carbs ?? 0) > 0 }
        s.insulinMarkers = rangedT.filter { ($0.insulin ?? 0) > 0 && ($0.carbs ?? 0) == 0 }

        let carbTreatments = s.mealMarkers
        let mealDays = Set(carbTreatments.map { cal.startOfDay(for: $0.date) }).count
        if mealDays > 0 { s.mealsPerDay = Double(carbTreatments.count) / Double(mealDays) }

        let carbTimes = carbTreatments.map { $0.date }.sorted()
        if carbTimes.count > 1 {
            var longest: TimeInterval = 0
            for i in 1..<carbTimes.count {
                longest = max(longest, carbTimes[i].timeIntervalSince(carbTimes[i - 1]))
            }
            s.longestFast = "\(Int(longest / 3600))h"
        }

        let bolus = rangedT.filter { $0.carbs != nil }.reduce(0.0) { $0 + ($1.insulin ?? 0) }
        let basal = rangedT.filter { $0.carbs == nil }.reduce(0.0) { $0 + ($1.insulin ?? 0) }
        let total = bolus + basal
        if total > 0 {
            let bolusPct = Int((bolus / total) * 100)
            s.bolusBasalSplit = "\(bolusPct)/\(100 - bolusPct)"
        }

        return s
    }

    func glucoseNear(_ date: Date) -> Int {
        guard !rangeEntries.isEmpty else { return 0 }
        var lo = 0
        var hi = rangeEntries.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if rangeEntries[mid].date < date { lo = mid + 1 } else { hi = mid }
        }
        var best = rangeEntries[lo]
        if lo > 0 {
            let prev = rangeEntries[lo - 1]
            if abs(prev.date.timeIntervalSince(date)) < abs(best.date.timeIntervalSince(date)) { best = prev }
        }
        return best.sgv
    }
}
