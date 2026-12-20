//
//  AppModel+Features.swift
//  CGMate
//
//  Time-in-range goals, weekly AI insights and meal-history context.
//

import Foundation

struct TIRSnapshot {
    var percent: Int
    var readings: Int
    var daysCovered: Double
}

extension AppModel {
    // MARK: Time in range

    func timeInRangeSnapshot(since start: Date) -> TIRSnapshot? {
        let window = recentEntries.filter { $0.date >= start }
        guard !window.isEmpty else { return nil }
        let inRange = window.filter { GlucoseZone.zone(for: $0.sgv) == .inRange }.count
        let percent = Int((Double(inRange) / Double(window.count) * 100).rounded())
        let earliest = window.map(\.date).min() ?? start
        return TIRSnapshot(
            percent: percent,
            readings: window.count,
            daysCovered: max(0, Date().timeIntervalSince(earliest)) / 86_400
        )
    }

    var tirToday: TIRSnapshot? {
        timeInRangeSnapshot(since: Calendar.current.startOfDay(for: Date()))
    }

    var tirLast7Days: TIRSnapshot? {
        timeInRangeSnapshot(since: Date().addingTimeInterval(-7 * 86_400))
    }

    // MARK: Stats window (1D = today or yesterday, otherwise a rolling range)

    var statsWindow: (start: Date, end: Date) {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        if statsRangeDays == 1 {
            if singleDayOffset == 1 {
                let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart
                return (yesterday, todayStart)
            }
            return (todayStart, calendar.date(byAdding: .day, value: 1, to: todayStart) ?? Date())
        }
        let start = calendar.date(byAdding: .day, value: -statsRangeDays, to: Date()) ?? Date()
        return (start, Date.distantFuture)
    }

    var rangeTitle: String {
        if statsRangeDays == 1 { return singleDayOffset == 1 ? "Yesterday" : "Today" }
        return "Last \(selectedStatsRange.label)"
    }

    // Re-slices the data already loaded (no network) after switching Today/Yesterday.
    func recomputeStats() {
        guard !recentEntries.isEmpty else { return }
        let entries = recentEntries
        let treatments = recentTreatments
        let days = statsRangeDays
        let window = statsWindow
        Task {
            let computed = await Task.detached(priority: .userInitiated) {
                GlucoseStats.compute(entries: entries, treatments: treatments, rangeDays: days, windowStart: window.start, windowEnd: window.end)
            }.value
            await MainActor.run { self.stats = computed }
        }
    }

    // MARK: Live Activity

    func syncLiveActivity() {
        let entries = recentEntries
        let goal = tirGoalPercent
        let enabled = liveActivityEnabled
        Task { @MainActor in
            await TIRLiveActivityManager.sync(enabled: enabled, entries: entries, goal: goal)
        }
    }

    // MARK: Meal history for AI

    // Pairs meals you logged in chat (name, carbs) with how glucose actually moved afterward.
    func mealHistoryContext(limit: Int = 6) -> String {
        let cutoff = Date().addingTimeInterval(-21 * 86_400)
        let impacts = MealImpact.compute(
            entries: recentEntries.filter { $0.date >= cutoff },
            treatments: recentTreatments.filter { $0.date >= cutoff }
        )
        guard !impacts.isEmpty else { return "" }

        let logged = conversations
            .flatMap(\.messages)
            .filter { $0.mealCarbs != nil && $0.timestamp >= cutoff }
            .sorted { $0.timestamp > $1.timestamp }

        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, h:mm a"

        var lines: [String] = []
        for meal in logged {
            guard let carbs = meal.mealCarbs else { continue }
            let match = impacts.min {
                abs($0.date.timeIntervalSince(meal.timestamp)) < abs($1.date.timeIntervalSince(meal.timestamp))
            }
            guard let impact = match, abs(impact.date.timeIntervalSince(meal.timestamp)) <= 30 * 60 else { continue }
            let name = meal.mealName ?? "meal"
            lines.append("- \(name), \(Int(carbs))g carbs on \(formatter.string(from: meal.timestamp)): glucose \(impact.baseline) to \(impact.peak) mg/dL (\(impact.rise >= 0 ? "+" : "")\(impact.rise)), peak at \(impact.minutesToPeak) min")
            if lines.count >= limit { break }
        }
        guard !lines.isEmpty else { return "" }

        return """


        The user's recent logged meals and how their glucose responded, for context only. Use it to recognise repeat meals or typical portions. Give your own estimate from the photo, and do not change numbers because of the glucose response:
        \(lines.joined(separator: "\n"))
        """
    }

    // MARK: Weekly insights

    private func insightsDigest() async -> String? {
        let cutoff = Date().addingTimeInterval(-7 * 86_400)
        let entries = recentEntries.filter { $0.date >= cutoff }
        guard entries.count > 50 else { return nil }

        let calendar = Calendar.current
        let blocks: [(String, ClosedRange<Int>)] = [
            ("Overnight 12a-6a", 0...5), ("Morning 6a-11a", 6...10),
            ("Afternoon 11a-5p", 11...16), ("Evening 5p-12a", 17...23)
        ]

        var digest = "Last 7 days of CGM data.\n"
        for (name, hours) in blocks {
            let slice = entries.filter { hours.contains(calendar.component(.hour, from: $0.date)) }
            guard !slice.isEmpty else { continue }
            let avg = slice.map(\.sgv).reduce(0, +) / slice.count
            let lows = slice.filter { $0.sgv < GlucoseThresholds.low }.count * 100 / slice.count
            let highs = slice.filter { $0.sgv > GlucoseThresholds.high }.count * 100 / slice.count
            digest += "\(name): average \(avg), \(lows)% low, \(highs)% high.\n"
        }

        // Daily time in range
        let byDay = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "EEE"
        let daily = byDay.keys.sorted().map { day -> String in
            let readings = byDay[day] ?? []
            let inRange = readings.filter { GlucoseZone.zone(for: $0.sgv) == .inRange }.count
            return "\(dayFormatter.string(from: day)) \(inRange * 100 / max(readings.count, 1))%"
        }
        digest += "Daily time in range: \(daily.joined(separator: ", ")).\n"

        // Low episodes (separate episodes when 30+ minutes apart)
        let lowReadings = entries.filter { $0.sgv < GlucoseThresholds.low }.sorted { $0.date < $1.date }
        var episodes: [Date] = []
        for reading in lowReadings {
            if let last = episodes.last, reading.date.timeIntervalSince(last) < 30 * 60 { continue }
            episodes.append(reading.date)
        }
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "EEE h a"
        digest += "Low episodes: \(episodes.count)"
        if !episodes.isEmpty {
            digest += " (\(episodes.prefix(8).map { timeFormatter.string(from: $0) }.joined(separator: ", ")))"
        }
        digest += ".\n"

        // Meal response by time of day
        let impacts = MealImpact.compute(entries: entries, treatments: recentTreatments.filter { $0.date >= cutoff })
        if !impacts.isEmpty {
            for (name, hours) in [("Breakfast-time meals", 5...10), ("Lunch-time meals", 11...15), ("Dinner-time meals", 16...22)] {
                let slice = impacts.filter { hours.contains(calendar.component(.hour, from: $0.date)) }
                guard !slice.isEmpty else { continue }
                let rise = slice.map(\.rise).reduce(0, +) / slice.count
                let carbs = Int(slice.map(\.carbs).reduce(0, +) / Double(slice.count))
                digest += "\(name): \(slice.count) meals, average \(carbs)g carbs, average rise \(rise) mg/dL.\n"
            }
        }

        return digest
    }

    func generateWeeklyInsights() async {
        await MainActor.run { self.isGeneratingInsights = true }
        defer { Task { @MainActor in self.isGeneratingInsights = false } }

        guard let digest = await insightsDigest() else {
            await MainActor.run {
                self.weeklyInsightsText = "Not enough data yet. Weekly insights need about a week of readings. Try the 7 Days range, then pull to refresh."
                self.weeklyInsightsDate = Date()
            }
            return
        }

        let prompt = """
        Here is one week of diabetes data. Write 3 to 4 short bullet points (each starting with "- ") describing the most useful patterns, such as a time of day that runs high or low, how different meals behave. Use the real numbers. Finish with one line starting with "Worth discussing:" that names one pattern to bring to a care team. Do not recommend insulin doses or changes to therapy.

        \(digest)
        """

        do {
            let analystInstructions = "You are a careful diabetes data analyst. You describe patterns in CGM data in plain, warm language. You never give medical advice or dosing instructions."
            // On-device by default, so nothing is sent to a third-party AI. Falls back to your chosen provider.
            let onDevice = UserDefaults.standard.object(forKey: "weeklyInsightsOnDevice") as? Bool ?? true
            let response: String
            if onDevice && isAppleIntelligenceAvailable {
                response = try await respondUsingAppleIntelligence(instructions: analystInstructions, prompt: prompt)
            } else {
                response = try await respondUsingSelectedProvider(instructions: analystInstructions, prompt: prompt)
            }
            await MainActor.run {
                self.weeklyInsightsText = response.trimmingCharacters(in: .whitespacesAndNewlines)
                self.weeklyInsightsDate = Date()
            }
        } catch {
            await MainActor.run {
                self.weeklyInsightsText = "Couldn't generate insights: \(error.localizedDescription)"
            }
        }
    }
}
