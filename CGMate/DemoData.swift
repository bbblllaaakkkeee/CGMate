//
//  DemoData.swift
//  CGMate
//
//  Demo mode fills the app with realistic sample glucose and meals, so you can look around
//  without connecting a data source. Nothing is sent anywhere in demo mode.
//

import Foundation

enum DemoMode {
    static let key = "demoMode"

    static var enabled: Bool { UserDefaults.standard.bool(forKey: key) }

    static var logged: [Treatment] = []

    static func set(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: key)
        if !on { logged = [] }
    }

    private struct Meal {
        let name: String
        let carbs: Double
        let protein: Double
        let fat: Double
        let gentleness: Double
    }

    private static let breakfasts = [
        Meal(name: "Oatmeal with berries", carbs: 45, protein: 9, fat: 6, gentleness: 0.8),
        Meal(name: "Scrambled eggs and toast", carbs: 28, protein: 18, fat: 14, gentleness: 0.6),
        Meal(name: "Greek yogurt with granola", carbs: 38, protein: 17, fat: 8, gentleness: 0.9)
    ]
    private static let lunches = [
        Meal(name: "Chicken burrito bowl", carbs: 62, protein: 34, fat: 16, gentleness: 1.0),
        Meal(name: "Turkey sandwich and apple", carbs: 52, protein: 24, fat: 10, gentleness: 1.1),
        Meal(name: "Chicken Caesar salad", carbs: 18, protein: 32, fat: 22, gentleness: 0.5)
    ]
    private static let dinners = [
        Meal(name: "Spaghetti with meat sauce", carbs: 78, protein: 28, fat: 18, gentleness: 1.3),
        Meal(name: "Salmon, rice and broccoli", carbs: 48, protein: 36, fat: 20, gentleness: 0.8),
        Meal(name: "Cheese pizza, two slices", carbs: 66, protein: 22, fat: 20, gentleness: 1.4)
    ]
    private static let snacks = [
        Meal(name: "Banana and peanut butter", carbs: 30, protein: 5, fat: 8, gentleness: 0.9),
        Meal(name: "Trail mix", carbs: 18, protein: 6, fat: 12, gentleness: 0.6)
    ]

    // Newest first, like a Nightscout response.
    static func generate(days: Int, now: Date = Date()) -> (entries: [GlucoseEntry], treatments: [Treatment]) {
        let calendar = Calendar.current
        var meals: [(date: Date, meal: Meal)] = []

        for dayOffset in 0...days {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let start = calendar.startOfDay(for: day)
            let jitter = { (seed: Int, range: Int) -> Int in (dayOffset * 7 + seed * 13) % range }
            let slots: [(hour: Double, list: [Meal], seed: Int)] = [
                (7.75 + Double(jitter(1, 40)) / 60, breakfasts, 1),
                (12.5 + Double(jitter(2, 50)) / 60, lunches, 2),
                (18.5 + Double(jitter(3, 60)) / 60, dinners, 3)
            ]
            for slot in slots {
                let date = start.addingTimeInterval(slot.hour * 3600)
                if date <= now {
                    meals.append((date, slot.list[(dayOffset + slot.seed) % slot.list.count]))
                }
            }
            if dayOffset % 2 == 0 {
                let date = start.addingTimeInterval(15.5 * 3600)
                if date <= now { meals.append((date, snacks[dayOffset % snacks.count])) }
            }
        }

        let step = 300.0
        let count = days * 288
        var entries: [GlucoseEntry] = []
        entries.reserveCapacity(count)

        for index in 0..<count {
            let time = now.addingTimeInterval(-Double(index) * step)
            let hour = Double(calendar.component(.hour, from: time)) + Double(calendar.component(.minute, from: time)) / 60
            var value = 108 + 9 * sin((hour - 4) / 24 * 2 * .pi)
            value += 5 * sin(Double(index) * 0.21) + 3 * sin(Double(index) * 0.057)
            for item in meals {
                let minutes = time.timeIntervalSince(item.date) / 60
                guard minutes > 0, minutes < 300 else { continue }
                let shape = (minutes / 60) * exp(1 - minutes / 60)
                value += item.meal.carbs * 0.95 * item.meal.gentleness * shape
            }
            entries.append(GlucoseEntry(sgv: Int(min(max(value, 56), 290)), date: time))
        }

        let treatments = meals.map { item in
            Treatment(
                carbs: item.meal.carbs,
                insulin: (item.meal.carbs / 12 * 2).rounded() / 2,
                date: item.date,
                notes: item.meal.name,
                protein: item.meal.protein,
                fat: item.meal.fat
            )
        }
        return (entries, treatments.sorted { $0.date > $1.date })
    }
}

extension AppModel {
    func loadDemoData(days: Int, window: (start: Date, end: Date)) async {
        let sample = DemoMode.generate(days: days)
        let computed = await Task.detached(priority: .userInitiated) {
            GlucoseStats.compute(entries: sample.entries, treatments: sample.treatments, rangeDays: days, windowStart: window.start, windowEnd: window.end)
        }.value
        await MainActor.run {
            self.recentEntries = sample.entries
            self.recentTreatments = (DemoMode.logged + sample.treatments).sorted { $0.date > $1.date }
            self.stats = computed
            self.pumpProfile = nil
            self.deviceStatus = nil
            self.tidepoolPumpSettings = nil
            self.lastLoadDate = Date()
            self.lastLoadedRangeDays = days
            self.isLoadingNightscout = false
            self.isRefreshingFromOptions = false
            self.nightscoutStatusMessage = "Demo mode: showing sample data."
            self.refreshStatusMessage = "Demo mode: sample data."
            MealJournal.shared.seedDemo(from: sample.treatments)
            self.saveWidgetSnapshot()
        }
    }
}
