//
//  GlucoseAlerts.swift
//  CGMate
//
//  Local glucose alerts, meal reminders and quick routes.
//  Alerts can only fire when CGMate refreshes (open, or iOS background refresh).
//

import SwiftUI
import UserNotifications

enum AlertDefaults {
    static func int(_ key: String, _ fallback: Int) -> Int {
        UserDefaults.standard.object(forKey: key) as? Int ?? fallback
    }

    static func bool(_ key: String, _ fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
    }
}

enum GlucoseAlerts {
    static var enabled: Bool { AlertDefaults.bool("alertsEnabled", false) }
    static var periodicEnabled: Bool { AlertDefaults.bool("periodicBgNotificationsEnabled", false) }
    static var periodicIntervalMinutes: Int { max(1, AlertDefaults.int("periodicBgNotificationIntervalMinutes", 10)) }
    static let periodicNotificationID = "periodic-bg-reading"
    private static let periodicLastSentKey = "periodicBgNotificationLastSent"

    static func shouldSendPeriodicNotification(lastSentDate: Date?, now: Date, intervalMinutes: Int) -> Bool {
        if intervalMinutes <= 0 { return true }
        guard let lastSentDate else { return true }
        let intervalSeconds = Double(intervalMinutes) * 60.0
        let toleranceSeconds = min(30.0, intervalSeconds * 0.2)
        return abs(now.timeIntervalSince(lastSentDate)) >= intervalSeconds - toleranceSeconds
    }

    static func evaluate(entries: [GlucoseEntry], trend: String = "", now: Date = Date()) {
        guard let latest = entries.max(by: { $0.date < $1.date }) else { return }
        let ageMinutes = Int(now.timeIntervalSince(latest.date) / 60)
        var immediateThresholdFired = false

        if enabled {
            let staleAfter = AlertDefaults.int("alertStaleMinutes", 30)
            if staleAfter > 0, ageMinutes >= staleAfter {
                fire(id: "stale", cooldownMinutes: 60, title: "No recent glucose readings", body: "The last reading was \(ageMinutes) minutes ago.", now: now)
                return
            }
            if ageMinutes < 20 {
                if AlertDefaults.bool("alertLowEnabled", true) {
                    let urgent = AlertDefaults.int("alertUrgentLowAt", 55)
                    let low = AlertDefaults.int("alertLowAt", 70)
                    if latest.sgv <= urgent {
                        immediateThresholdFired = fire(id: "urgentLow", cooldownMinutes: 15, title: "Urgent low: \(GlucoseUnit.string(latest.sgv)) \(GlucoseUnit.label)", body: "Treat now and recheck.", now: now)
                    } else if latest.sgv < low {
                        immediateThresholdFired = fire(id: "low", cooldownMinutes: 20, title: "Low: \(GlucoseUnit.string(latest.sgv)) \(GlucoseUnit.label)", body: "Glucose is below \(GlucoseUnit.string(low)).", now: now)
                    }
                }
                if AlertDefaults.bool("alertHighEnabled", true) {
                    let high = AlertDefaults.int("alertHighAt", 250)
                    if latest.sgv > high {
                        immediateThresholdFired = fire(id: "high", cooldownMinutes: 90, title: "High: \(GlucoseUnit.string(latest.sgv)) \(GlucoseUnit.label)", body: "Glucose is above \(GlucoseUnit.string(high)).", now: now) || immediateThresholdFired
                    }
                }
            }
        }

        if periodicEnabled && ageMinutes < 20 && !immediateThresholdFired {
            evaluatePeriodic(entries: entries, latest: latest, trend: trend, now: now)
        }
    }

    private static func evaluatePeriodic(entries: [GlucoseEntry], latest: GlucoseEntry, trend: String, now: Date) {
        let lastSent = UserDefaults.standard.object(forKey: periodicLastSentKey) as? Date
        guard shouldSendPeriodicNotification(lastSentDate: lastSent, now: now, intervalMinutes: periodicIntervalMinutes) else { return }

        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [periodicNotificationID])

        let content = UNMutableNotificationContent()
        let arrow = trend.trimmingCharacters(in: .whitespacesAndNewlines)
        content.title = arrow.isEmpty
            ? "\(GlucoseUnit.string(latest.sgv)) \(GlucoseUnit.label)"
            : "\(GlucoseUnit.string(latest.sgv)) \(GlucoseUnit.label) \(arrow)"

        let sorted = entries.sorted(by: { $0.date > $1.date })
        if sorted.count > 1 {
            let delta = sorted[0].sgv - sorted[1].sgv
            let sign = delta >= 0 ? "+" : ""
            let formattedDelta = GlucoseUnit.isMmol
                ? String(format: "%@%.1f %@", sign, Double(delta) / 18.0182, GlucoseUnit.label)
                : "\(sign)\(delta) \(GlucoseUnit.label)"
            content.body = formattedDelta
        } else {
            content.body = "Current glucose"
        }
        // Sound is required so iOS alerts on iPhone and mirrors the notification to Apple Watch.
        content.sound = .default

        UserDefaults.standard.set(now, forKey: periodicLastSentKey)
        center.add(UNNotificationRequest(identifier: periodicNotificationID, content: content, trigger: nil))
    }

    @discardableResult
    private static func fire(id: String, cooldownMinutes: Int, title: String, body: String, now: Date) -> Bool {
        let key = "alertLast-\(id)"
        if let last = UserDefaults.standard.object(forKey: key) as? Date,
           now.timeIntervalSince(last) < TimeInterval(cooldownMinutes * 60) { return false }
        UserDefaults.standard.set(now, forKey: key)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "alert-\(id)-\(Int(now.timeIntervalSince1970))", content: content, trigger: trigger))
        return true
    }
}

enum MealReminders {
    static let slots: [(key: String, label: String, defaultMinutes: Int)] = [
        ("breakfast", "Breakfast", 8 * 60),
        ("lunch", "Lunch", 12 * 60 + 30),
        ("dinner", "Dinner", 18 * 60 + 30)
    ]

    static func sync() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: slots.map { "mealReminder-\($0.key)" })
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            for slot in slots where AlertDefaults.bool("mealRemind-\(slot.key)", false) {
                let minutes = AlertDefaults.int("mealRemindTime-\(slot.key)", slot.defaultMinutes)
                let content = UNMutableNotificationContent()
                content.title = "Log your \(slot.label.lowercased())?"
                content.body = "Open your meals to log it in one tap."
                content.sound = .default
                var components = DateComponents()
                components.hour = minutes / 60
                components.minute = minutes % 60
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                center.add(UNNotificationRequest(identifier: "mealReminder-\(slot.key)", content: content, trigger: trigger))
            }
        }
    }
}

@Observable
@MainActor
final class QuickRoute {
    static let shared = QuickRoute()
    var showLibrary = false
    var showBody = false
    var showJournal = false
}

struct QuickRouteModifier: ViewModifier {
    @State private var route = QuickRoute.shared

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $route.showLibrary) { MealLibraryView() }
            .sheet(isPresented: $route.showBody) { BodyLogView() }
            .sheet(isPresented: $route.showJournal) { MealJournalView() }
    }
}

extension View {
    func quickRoutes() -> some View { modifier(QuickRouteModifier()) }
}
