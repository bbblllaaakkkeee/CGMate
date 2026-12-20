//
//  CGMateApp.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//

import SwiftUI

@main
struct CGMateApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var appModel: AppModel

    init() {
        BackgroundRefresh.register()
        CloudSync.shared.applySettingsIfNewer()
        _appModel = State(initialValue: AppModel())
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appModel)
                .preferredColorScheme(appModel.selectedAppearance.colorScheme)
                .task {
                    BackgroundRefresh.model = appModel
                    CloudSync.shared.start()
                    if UserDefaults.standard.bool(forKey: "pendingSnapFlag") {
                        UserDefaults.standard.set(false, forKey: "pendingSnapFlag")
                        appModel.pendingSnap = true
                    }
                    appModel.requestNotificationPermission()
                    appDelegate.appModel = appModel
                    PatternAlerts.removeLegacy()
                    MealSpotlight.reindex(MealJournal.shared.entries)
                    CoachNotifications.syncWeekly()
                    MealReminders.sync()
                    WatchBridge.shared.start()
                    Task { await HealthSync.shared.sync() }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background {
                        BackgroundRefresh.schedule()
                        BackgroundKeepAlive.shared.enterBackground(model: appModel)
                        CloudSync.shared.pushAll()
                    }
                    if phase == .active {
                        BackgroundKeepAlive.shared.enterForeground()
                        if UserDefaults.standard.bool(forKey: "pendingSnapFlag") {
                            UserDefaults.standard.set(false, forKey: "pendingSnapFlag")
                            appModel.pendingSnap = true
                        }
                    }
                }
                .onOpenURL { url in
                    if url.host == "coach" { appModel.pendingCoachOpen = true }
                    if url.host == "snap" { appModel.pendingSnap = true }
                    if url.host == "meal" { QuickRoute.shared.showLibrary = true }
                }
        }
    }
}
