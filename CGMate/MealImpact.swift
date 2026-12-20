//
//  MealImpact.swift
//  CGMate
//
//  Works out how each logged meal moved glucose, using readings and treatments
//  already loaded from your data source (Nightscout or Tidepool).
//

import Foundation

struct MealImpactPoint: Identifiable {
    let id = UUID()
    let minutes: Int
    let sgv: Int
}

struct MealImpact: Identifiable {
    let id: UUID
    let date: Date
    let carbs: Double
    let insulin: Double
    let baseline: Int
    let peak: Int
    let minutesToPeak: Int
    let minutesToReturn: Int?
    let stayedInRange: Bool
    let points: [MealImpactPoint]

    var rise: Int { peak - baseline }

    static func compute(entries: [GlucoseEntry], treatments: [Treatment]) -> [MealImpact] {
        let sorted = entries.sorted { $0.date < $1.date }
        guard sorted.count > 6 else { return [] }

        let meals = treatments
            .filter { ($0.carbs ?? 0) >= 5 }
            .sorted { $0.date < $1.date }

        var results: [MealImpact] = []
        for meal in meals {
            let windowStart = meal.date.addingTimeInterval(-30 * 60)
            let windowEnd = meal.date.addingTimeInterval(180 * 60)
            let window = sorted.filter { $0.date >= windowStart && $0.date <= windowEnd }
            guard window.count >= 6 else { continue }

            let before = window.filter { $0.date <= meal.date }
            guard let baselineEntry = before.last ?? window.first else { continue }
            guard abs(baselineEntry.date.timeIntervalSince(meal.date)) <= 30 * 60 else { continue }

            let after = window.filter { $0.date >= meal.date }
            guard let peakEntry = after.max(by: { $0.sgv < $1.sgv }) else { continue }

            let minutesToPeak = Int(peakEntry.date.timeIntervalSince(meal.date) / 60)
            let peakIsHigh = peakEntry.sgv > GlucoseThresholds.high

            var minutesToReturn: Int? = nil
            if peakIsHigh,
               let back = after.first(where: { $0.date > peakEntry.date && $0.sgv <= GlucoseThresholds.high }) {
                minutesToReturn = Int(back.date.timeIntervalSince(meal.date) / 60)
            }

            let insulin = treatments
                .filter { abs($0.date.timeIntervalSince(meal.date)) <= 15 * 60 }
                .reduce(0.0) { $0 + ($1.insulin ?? 0) }

            let points = window.map {
                MealImpactPoint(minutes: Int($0.date.timeIntervalSince(meal.date) / 60), sgv: $0.sgv)
            }

            results.append(MealImpact(
                id: meal.id,
                date: meal.date,
                carbs: meal.carbs ?? 0,
                insulin: insulin,
                baseline: baselineEntry.sgv,
                peak: peakEntry.sgv,
                minutesToPeak: max(0, minutesToPeak),
                minutesToReturn: minutesToReturn,
                stayedInRange: !peakIsHigh,
                points: points
            ))
        }
        return results.sorted { $0.date > $1.date }
    }
}
