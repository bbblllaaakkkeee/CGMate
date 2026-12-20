//
//  MealLogging.swift
//  CGMate
//
//  Logs a meal to your data source (or saves it offline), and offers a pre-meal timer reminder.
//

import SwiftUI
import UserNotifications

enum PreBolus {
    static func start(minutes: Int, meal: String) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized else { return false }
        center.removePendingNotificationRequests(withIdentifiers: ["prebolus"])
        let content = UNMutableNotificationContent()
        content.title = "Time to eat"
        content.body = "Your \(minutes) minute timer is up. Enjoy your \(meal)."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(minutes * 60), repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: "prebolus", content: content, trigger: trigger))
            return true
        } catch {
            return false
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["prebolus"])
    }
}

extension AppModel {
    // Logs a meal (with optional insulin you already took). With no connection it is saved and uploaded later.
    func logMeal(name: String, carbs: Double, protein: Double, fat: Double, fiber: Double = 0, insulin: Double?, photo: Data? = nil, addToJournal: Bool = true) async throws {
        let now = Date()
        let local = Treatment(
            carbs: carbs > 0 ? carbs : nil,
            insulin: (insulin ?? 0) > 0 ? insulin : nil,
            date: now,
            notes: name,
            protein: protein > 0 ? protein : nil,
            fat: fat > 0 ? fat : nil
        )

        if DemoMode.enabled {
            DemoMode.logged.append(local)
            recentTreatments.insert(local, at: 0)
            if addToJournal && carbs > 0 {
                MealJournal.shared.add(name: name, carbs: carbs, protein: protein, fat: fat, fiber: fiber, photo: photo, date: now)
            }
            return
        }

        var queued = false
        let client = NightscoutClient(baseURL: nightscoutURL, apiSecret: nightscoutSecret)
        do {
            try await client.logTreatment(
                carbs: local.carbs,
                insulin: local.insulin,
                notes: name,
                protein: local.protein,
                fat: local.fat,
                fiber: fiber > 0 ? fiber : nil,
                date: now
            )
        } catch {
            guard PendingQueue.isConnectivity(error) else { throw error }
            PendingQueue.shared.add(PendingMeal(date: now, name: name, carbs: carbs, protein: protein, fat: fat, fiber: fiber, insulin: insulin))
            recentTreatments.insert(local, at: 0)
            queued = true
        }

        if addToJournal && carbs > 0 {
            MealJournal.shared.add(name: name, carbs: carbs, protein: protein, fat: fat, fiber: fiber, photo: photo, date: now)
        }
        if !queued { await loadData() }
    }
}
