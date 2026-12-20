//
//  NotificationRouter.swift
//  CGMate
//
//  Opens Home and highlights the daily summary when you tap the daily recap notification.
//

import UIKit
import UserNotifications

extension Notification.Name {
    static let openDailyRecap = Notification.Name("CGMateOpenDailyRecap")
}

// Remembers a tap that arrived before the UI existed (cold launch from the notification).
enum RecapRouter {
    @MainActor static var pending = false
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var appModel: AppModel?

    // Best-effort background refresh so the widget and Live Activity stay current.
    func application(_ application: UIApplication, performFetchWithCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        let model = appModel
        Task { @MainActor in
            if let model {
                await model.loadData()
                completionHandler(.newData)
            } else {
                completionHandler(.noData)
            }
        }
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        application.setMinimumBackgroundFetchInterval(UIApplication.backgroundFetchIntervalMinimum)
        return true
    }

    @MainActor func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let identifier = response.notification.request.identifier
        if identifier == "weeklyCoach" {
            await MainActor.run { CoachRouter.send(.ask(CoachPrompts.weeklyReview)) }
            return
        }
        if identifier.hasPrefix("mealReminder") {
            await MainActor.run { QuickRoute.shared.showLibrary = true }
            return
        }
        if identifier.hasPrefix("changeReview") {
            await MainActor.run { CoachRouter.send(.changes) }
            return
        }
        guard identifier == "dailySummary" else { return }
        await MainActor.run {
            RecapRouter.pending = true
            NotificationCenter.default.post(name: .openDailyRecap, object: nil)
        }
    }

    @MainActor func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
