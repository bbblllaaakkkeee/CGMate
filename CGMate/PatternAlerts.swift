//
//  PatternAlerts.swift
//  CGMate
//
//  Pattern alerts were removed. This only clears any scheduled pattern notifications that an
//  earlier build left on the device. The file can be deleted from the project if you like.
//

import UserNotifications

enum PatternAlerts {
    static func removeLegacy() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["pattern-high", "pattern-low"])
        UserDefaults.standard.removeObject(forKey: "patternAlertsEnabled")
    }
}
