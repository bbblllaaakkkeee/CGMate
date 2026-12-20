//
//  TIRLiveActivityManager.swift
//  CGMate
//
//  Starts, updates and ends the Live BG + Time in Range Live Activity.
//

import ActivityKit
import Foundation

enum TIRLiveActivityManager {
    static func sync(enabled: Bool, entries: [GlucoseEntry], goal: Int) async {
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            await endAll()
            return
        }

        let calendar = Calendar.current
        let now = Date()
        let dayStart = calendar.startOfDay(for: now)
        let weekStart = now.addingTimeInterval(-7 * 86_400)

        let todayEntries = entries.filter { $0.date >= dayStart }.sorted { $0.date < $1.date }
        let weekEntries = entries.filter { $0.date >= weekStart }

        let sorted = entries.sorted { $0.date < $1.date }
        let latest = sorted.last
        let previous = sorted.dropLast().last
        let latestBG = latest?.sgv ?? 0
        let trendArrow: String = {
            guard let latest, let previous else { return "→" }
            let minutes = max(1, latest.date.timeIntervalSince(previous.date) / 60)
            let rate = Double(latest.sgv - previous.sgv) / minutes
            switch rate {
            case 3...: return "↑↑"
            case 2..<3: return "↑"
            case 1..<2: return "↗"
            case ...(-3): return "↓↓"
            case -3 ..< -2: return "↓"
            case -2 ..< -1: return "↘"
            default: return "→"
            }
        }()

        let todayInRange = todayEntries.filter { GlucoseZone.zone(for: $0.sgv) == .inRange }.count
        let tirPercent = todayEntries.isEmpty ? 0 : Int((Double(todayInRange) / Double(todayEntries.count) * 100).rounded())

        let weekInRange = weekEntries.filter { GlucoseZone.zone(for: $0.sgv) == .inRange }.count
        let weekPercent = weekEntries.isEmpty ? tirPercent : Int((Double(weekInRange) / Double(weekEntries.count) * 100).rounded())

        var lowsToday = 0
        var lastLow: Date?
        for entry in todayEntries where entry.sgv < GlucoseThresholds.low {
            if let prev = lastLow, entry.date.timeIntervalSince(prev) < 30 * 60 { continue }
            lowsToday += 1
            lastLow = entry.date
        }

        let state = TIRActivityAttributes.ContentState(
            tirPercent: tirPercent,
            goalPercent: goal,
            lowsToday: lowsToday,
            weekPercent: weekPercent,
            readingsToday: todayEntries.count,
            latestBG: latestBG,
            trendArrow: trendArrow,
            updatedAt: latest?.date ?? now
        )

        let content = ActivityContent(state: state, staleDate: now.addingTimeInterval(20 * 60))

        if let existing = Activity<TIRActivityAttributes>.activities.first {
            await existing.update(content)
            for extra in Activity<TIRActivityAttributes>.activities.dropFirst() {
                await extra.end(nil, dismissalPolicy: .immediate)
            }
        } else {
            let attributes = TIRActivityAttributes(dayStart: dayStart)
            _ = try? Activity<TIRActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        }
    }

    static func endAll() async {
        for activity in Activity<TIRActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
