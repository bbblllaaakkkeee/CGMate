//
//  NotificationsSettingsView.swift
//  CGMate
//
//  Created by Blake K on 8/2/26.
//

import SwiftUI
import UserNotifications

struct NotificationsSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("periodicBgNotificationsEnabled") private var periodicEnabled = false
    @AppStorage("periodicBgNotificationIntervalMinutes") private var periodicInterval = 10
    @AppStorage(BackgroundKeepAlive.enabledKey) private var keepAliveEnabled = true
    @AppStorage("alertsEnabled") private var alertsEnabled = false
    @AppStorage("alertLowEnabled") private var lowOn = true
    @AppStorage("alertLowAt") private var lowAt = 70
    @AppStorage("alertUrgentLowAt") private var urgentAt = 55
    @AppStorage("alertHighEnabled") private var highOn = true
    @AppStorage("alertHighAt") private var highAt = 250
    @AppStorage("alertStaleMinutes") private var staleMinutes = 30
    @AppStorage(CoachNotifications.weeklyKey) private var weeklyReview = true
    @AppStorage(CoachNotifications.reminderKey) private var changeReminders = true
    
    var notificationTime: Binding<Date> {
        Binding(
            get: {
                var components = DateComponents()
                components.hour = appModel.notificationHour
                components.minute = appModel.notificationMinute
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { newDate in
                let components = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                appModel.notificationHour = components.hour ?? 8
                appModel.notificationMinute = components.minute ?? 0
            }
        )
    }
    
    var body: some View {
        List {
            Section {
                Toggle("Live BG + TIR Dynamic Island", isOn: Binding(
                    get: { appModel.liveActivityEnabled },
                    set: {
                        appModel.liveActivityEnabled = $0
                        appModel.syncLiveActivity()
                    }
                ))
            } header: {
                Text("Live Activity & Dynamic Island")
            } footer: {
                Text("Shows your live glucose, trend arrow, and Today's Time in Range on the Lock Screen and Dynamic Island.")
            }

            Section {
                Toggle("Glucose Notifications", isOn: $periodicEnabled)
                    .onChange(of: periodicEnabled) { _, isOn in
                        if isOn {
                            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
                        }
                    }
                if periodicEnabled {
                    Stepper("Interval: \(periodicInterval) min", value: $periodicInterval, in: 1...120, step: 1)
                    HStack(spacing: 8) {
                        Text("Presets")
                            .foregroundStyle(.secondary)
                        Spacer()
                        ForEach([5, 10, 15, 30], id: \.self) { mins in
                            Button("\(mins)m") { periodicInterval = mins }
                                .buttonStyle(.bordered)
                                .tint(periodicInterval == mins ? .accentColor : .secondary)
                        }
                    }
                }
                Toggle("Background Keep-Alive", isOn: $keepAliveEnabled)
                    .onChange(of: keepAliveEnabled) { _, _ in
                        BackgroundKeepAlive.shared.syncPreference(model: nil)
                    }
            } header: {
                Text("Periodic Glucose")
            } footer: {
                Text("Sends a push notification with your current blood sugar every \(periodicInterval) minutes (with sound so it mirrors to Apple Watch). Background Keep-Alive uses silent mixing audio so Nightscout keeps pulling readings all day.")
            }

            Section {
                Toggle("Glucose Alerts", isOn: $alertsEnabled)
                    .onChange(of: alertsEnabled) { _, isOn in
                        if isOn {
                            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
                        }
                    }
                if alertsEnabled {
                    Toggle("Low Alert", isOn: $lowOn)
                    if lowOn {
                        Stepper("Below \(GlucoseUnit.string(lowAt)) \(GlucoseUnit.label)", value: $lowAt, in: 55...90, step: 1)
                        Stepper("Urgent Low at \(GlucoseUnit.string(urgentAt)) \(GlucoseUnit.label)", value: $urgentAt, in: 40...70, step: 1)
                    }
                    Toggle("High Alert", isOn: $highOn)
                    if highOn {
                        Stepper("Above \(GlucoseUnit.string(highAt)) \(GlucoseUnit.label)", value: $highAt, in: 150...400, step: 10)
                    }
                    Picker("Missing Data Alert", selection: $staleMinutes) {
                        Text("Off").tag(0)
                        Text("15 minutes").tag(15)
                        Text("30 minutes").tag(30)
                        Text("45 minutes").tag(45)
                        Text("60 minutes").tag(60)
                    }
                }
            } header: {
                Text("Glucose Alerts")
            } footer: {
                Text("Keep your CGM's own alarms or Nightscout alarms enabled for critical safety alerts.")
            }

            Section {
                Toggle("Daily Summary", isOn: Binding(
                    get: { appModel.dailySummaryNotificationsEnabled },
                    set: { newValue in
                        if newValue {
                            appModel.requestNotificationPermission()
                        } else {
                            appModel.dailySummaryNotificationsEnabled = false
                        }
                    }
                ))
                
                if appModel.dailySummaryNotificationsEnabled {
                    DatePicker("Time", selection: notificationTime, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Daily Summary")
            } footer: {
                Text("Get a notification each day with a quick recap of yesterday's glucose, carbs, and insulin.")
            }

            Section {
                ForEach(MealReminders.slots, id: \.key) { slot in
                    MealReminderRow(slot: slot)
                }
            } header: {
                Text("Meal Reminders")
            } footer: {
                Text("A daily nudge that opens your meal library so logging takes one tap.")
            }
            
            Section {
                Toggle("Weekly Coach Review", isOn: $weeklyReview)
                Toggle("Therapy Change Reminders", isOn: $changeReminders)
            } header: {
                Text("Coach")
            } footer: {
                Text("A Sunday 9 AM nudge to review your week, and a reminder 4 days after you log a therapy change to see how it did.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Notifications")
        .onChange(of: weeklyReview) { _, _ in CoachNotifications.syncWeekly() }
    }
}
