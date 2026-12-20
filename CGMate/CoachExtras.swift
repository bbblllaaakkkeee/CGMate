//
//  CoachExtras.swift
//  CGMate
//
//  Shared coach models, routing, reminders and storage.
//

import SwiftUI
import UserNotifications

struct TherapyChange: Identifiable, Codable, Hashable {
    var id = UUID()
    var date: Date
    var kind: String
    var detail: String
    var note: String
}

struct HealthEvent: Identifiable, Codable, Hashable {
    var id = UUID()
    var date: Date
    var kind: String
    var note: String
    var sourceID: String? = nil

    static let kinds = ["Exercise", "Illness", "Site change", "Stress", "Alcohol", "Other"]

    static func icon(for kind: String) -> String {
        switch kind {
        case "Exercise": return "figure.run"
        case "Illness": return "thermometer.medium"
        case "Site change": return "cross.vial"
        case "Stress": return "bolt.heart"
        case "Alcohol": return "wineglass"
        default: return "tag"
        }
    }
}

struct CoachMessage: Identifiable, Codable, Hashable {
    var id = UUID()
    var isUser: Bool
    var text: String
    var date = Date()
}

struct ChangeOutcome {
    var before: Int?
    var after: Int?
    var daysSince: Int
}

enum TherapyStore {
    static let changesKey = "coachTherapyChanges"
    static let eventsKey = "coachEvents"

    static func loadChanges() -> [TherapyChange] {
        guard let data = UserDefaults.standard.data(forKey: changesKey),
              let list = try? JSONDecoder().decode([TherapyChange].self, from: data) else { return [] }
        return list
    }

    static func loadEvents() -> [HealthEvent] {
        guard let data = UserDefaults.standard.data(forKey: eventsKey),
              let list = try? JSONDecoder().decode([HealthEvent].self, from: data) else { return [] }
        return list
    }
}

enum LowEpisodes {
    // A run of consecutive low readings counts as one low.
    static func count(in entries: [GlucoseEntry]) -> Int {
        var lows = 0
        var inLow = false
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            let isLow = GlucoseZone.zone(for: entry.sgv) == .low
            if isLow && !inLow { lows += 1 }
            inLow = isLow
        }
        return lows
    }
}

enum CoachPrompts {
    static let weeklyReview = "Give me my weekly review: what went well, the one pattern that stands out most, and one thing to try next week."
}

enum CoachAction: Equatable {
    case focus
    case changes
    case events
    case ask(String)
}

extension Notification.Name {
    static let openCoach = Notification.Name("CGMateOpenCoach")
}

// Remembers a request that arrived before the Coach screen existed (cold launch from a notification or Siri).
@MainActor
enum CoachRouter {
    static var pending: CoachAction?

    static func send(_ action: CoachAction) {
        pending = action
        NotificationCenter.default.post(name: .openCoach, object: nil)
    }
}

enum CoachNotifications {
    static let weeklyKey = "weeklyCoachReviewEnabled"
    static let reminderKey = "changeReminderEnabled"

    static var weeklyEnabled: Bool {
        UserDefaults.standard.object(forKey: weeklyKey) as? Bool ?? true
    }

    static var remindersEnabled: Bool {
        UserDefaults.standard.object(forKey: reminderKey) as? Bool ?? true
    }

    // Sunday 9 AM nudge to review the week.
    @MainActor static func syncWeekly() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["weeklyCoach"])
        guard weeklyEnabled else { return }
        let digest = WeeklyDigest.body()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = digest == nil ? "Weekly coach review" : "Your week in CGMate"
            content.body = digest ?? "See how your week went and one thing to try next."
            content.sound = .default
            var components = DateComponents()
            components.weekday = 1
            components.hour = 9
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            center.add(UNNotificationRequest(identifier: "weeklyCoach", content: content, trigger: trigger))
        }
    }

    // Reminder a few days after a therapy change to look at how it did.
    static func scheduleChangeReview(for change: TherapyChange, afterDays: Int = 4) {
        guard remindersEnabled else { return }
        let interval = change.date.addingTimeInterval(TimeInterval(afterDays) * 86_400).timeIntervalSinceNow
        guard interval > 60 else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = "How did your change do?"
            content.body = "\(change.kind): \(change.detail). See your time in range since."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            center.add(UNNotificationRequest(identifier: "changeReview-\(change.id.uuidString)", content: content, trigger: trigger))
        }
    }

    static func cancelChangeReview(id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["changeReview-\(id.uuidString)"])
    }
}
