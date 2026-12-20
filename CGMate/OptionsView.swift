//
//  OptionsView.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//

import SwiftUI

struct OptionsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("periodicBgNotificationsEnabled") private var periodicBgEnabled = false
    @AppStorage("periodicBgNotificationIntervalMinutes") private var periodicBgInterval = 10
    @AppStorage("alertsEnabled") private var alertsEnabled = false

    private var notificationsSummary: String {
        if periodicBgEnabled {
            return "Every \(periodicBgInterval)m"
        } else if alertsEnabled {
            return "Alerts On"
        } else if appModel.dailySummaryNotificationsEnabled {
            return "Daily"
        }
        return "Off"
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section("Data Source") {
                    NavigationLink {
                        DataSourceSettingsView()
                    } label: {
                        HStack {
                            Label("Source", systemImage: "externaldrive.connected.to.line.below")
                            Spacer()
                            Text(appModel.selectedSource.label)
                                .foregroundStyle(.secondary)
                        }
                    }

                    NavigationLink {
                        ConnectionTestView()
                    } label: {
                        Label("Connection", systemImage: "antenna.radiowaves.left.and.right")
                    }

                    Button {
                        Task { await appModel.loadData() }
                    } label: {
                        HStack {
                            Label("Refresh Data Now", systemImage: "arrow.clockwise")
                            Spacer()
                            if appModel.isRefreshingFromOptions {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(appModel.isRefreshingFromOptions)
                    
                    Text(appModel.nightscoutStatusMessage.isEmpty ? appModel.refreshStatusMessage : appModel.nightscoutStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .opacity((appModel.nightscoutStatusMessage.isEmpty && appModel.refreshStatusMessage.isEmpty) ? 0 : 1)
                        .frame(minHeight: 16, alignment: .leading)
                }

                Section("Notifications") {
                    NavigationLink {
                        NotificationsSettingsView()
                    } label: {
                        HStack {
                            Label("Notifications & Alerts", systemImage: "bell.badge")
                            Spacer()
                            Text(notificationsSummary)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    NavigationLink {
                        GlucoseRangeSettingsView()
                    } label: {
                        Label("Target Range", systemImage: "scope")
                    }
                    NavigationLink {
                        UnitsProfileSettingsView()
                    } label: {
                        Label("Units & Profile", systemImage: "ruler")
                    }
                    Stepper(value: Binding(
                        get: { appModel.tirGoalPercent },
                        set: { appModel.tirGoalPercent = $0 }
                    ), in: 50...95, step: 5) {
                        HStack {
                            Text("Time in Range Goal")
                            Spacer()
                            Text("\(appModel.tirGoalPercent)%")
                                .foregroundStyle(.secondary)
                        }
                    }
                    NavigationLink {
                        GoalsSettingsView()
                    } label: {
                        Label("Daily Goals & Streaks", systemImage: "flame")
                    }
                } header: {
                    Text("Glucose & Goals")
                }

                Section("Display & Appearance") {
                    Picker("Accent Color", selection: Binding(
                        get: { appModel.accentColorIndex },
                        set: { appModel.accentColorIndex = $0 }
                    )) {
                        ForEach(ColorTheme.allCases, id: \.rawValue) { theme in
                            Text(theme.name).tag(theme.rawValue)
                        }
                    }
                    
                    Picker("Appearance", selection: Binding(
                        get: { appModel.appearanceModeIndex },
                        set: { appModel.appearanceModeIndex = $0 }
                    )) {
                        ForEach(AppearanceMode.allCases, id: \.rawValue) { mode in
                            Text(mode.name).tag(mode.rawValue)
                        }
                    }
                    
                    Picker("Stats Range", selection: Binding(
                        get: { appModel.statsRangeDays },
                        set: { appModel.statsRangeDays = $0 }
                    )) {
                        ForEach(StatsRange.allCases, id: \.rawValue) { range in
                            Text(range.label).tag(range.rawValue)
                        }
                    }
                    
                    if appModel.statsRangeDays == 1 {
                        Picker("1 Day Shows", selection: Binding(
                            get: { appModel.singleDayOffset },
                            set: { appModel.singleDayOffset = $0 }
                        )) {
                            Text("Today").tag(0)
                            Text("Yesterday").tag(1)
                        }
                    }
                    
                    HStack {
                        Text("Text Size")
                        Spacer()
                        Button {
                            appModel.decreaseTextSize()
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                        }
                        .disabled(appModel.textSizeIndex == 0)
                        
                        Text(appModel.selectedTextSize.label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 70)
                        
                        Button {
                            appModel.increaseTextSize()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                        }
                        .disabled(appModel.textSizeIndex == AppTextSize.allCases.count - 1)
                    }
                    .buttonStyle(.plain)
                    .tint(appModel.selectedTheme.color)

                    NavigationLink { ChartSettingsView() } label: { Label("Colors & Charts", systemImage: "paintpalette") }
                    NavigationLink { HomeSettingsView() } label: { Label("Home Screen", systemImage: "house") }
                    NavigationLink { DashboardSettingsView() } label: { Label("Dashboard Layout", systemImage: "rectangle.3.group") }
                    NavigationLink { CardSettingsView() } label: { Label("Stat Cards", systemImage: "square.grid.2x2") }
                }

                Section("Apple Watch & Widgets") {
                    NavigationLink { WatchSettingsView() } label: { Label("Apple Watch", systemImage: "applewatch") }
                    NavigationLink { StandBySettingsView() } label: { Label("StandBy Widget", systemImage: "moon.stars") }
                    NavigationLink { DeskDisplayView() } label: { Label("Desk Display", systemImage: "display") }
                    NavigationLink { SiriSettingsView() } label: { Label("Siri & Shortcuts", systemImage: "mic") }
                }

                Section("CGMate+ & Trio Handoff") {
                    NavigationLink { CGMatePlusSettingsView() } label: { Label("CGMate+ Features & Live Activity", systemImage: "sparkles.rectangle.stack") }
                    NavigationLink { InsulinAppHandoffSettingsView() } label: { Label("Insulin App Handoff", systemImage: "arrow.up.forward.app") }
                    NavigationLink { MiddleTabSettingsView() } label: { Label("Middle Tab Layout", systemImage: "rectangle.grid.1x2") }
                }

                Section("Meals & Insights") {
                    NavigationLink { MealSettingsView() } label: { Label("Meals & Carbs", systemImage: "fork.knife") }
                    NavigationLink { MealJournalView(embedded: true) } label: { Label("Meal Journal", systemImage: "camera.viewfinder") }
                    NavigationLink { MealToolsSettingsView() } label: { Label("Meal Tools", systemImage: "fork.knife.circle") }
                    NavigationLink { ScanSettingsView() } label: { Label("Label Scanning", systemImage: "text.viewfinder") }
                    NavigationLink { MealResultSettingsView() } label: { Label("Meal Result Format", systemImage: "text.alignleft") }
                    NavigationLink { InsightsSettingsView() } label: { Label("Heatmap & Compare", systemImage: "square.grid.3x3.fill") }
                    NavigationLink { SmartSettingsView() } label: { Label("Insights & Planning", systemImage: "wand.and.stars") }
                }
                
                Section {
                    NavigationLink {
                        ProviderSettingsView()
                    } label: {
                        HStack {
                            Label("Chat & Insights Provider", systemImage: "cpu")
                            Spacer()
                            Text(appModel.selectedProvider.label)
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Label("Summaries", systemImage: "apple.logo")
                        Spacer()
                        Text(appModel.isAppleIntelligenceAvailable ? "Apple Intelligence" : "Unavailable")
                            .foregroundStyle(.secondary)
                    }

                    NavigationLink { CoachSettingsView() } label: { Label("Coach", systemImage: "sparkles") }
                    NavigationLink { AISharingSettingsView() } label: { Label("AI & Data Sharing", systemImage: "hand.raised") }
                } header: {
                    Text("AI & Coach")
                } footer: {
                    Text("Daily and conversation summaries always use on-device Apple Intelligence, so they never leave your iPhone. Chat, coach and weekly insights use the provider you choose.")
                }

                Section("Data, Health & Privacy") {
                    NavigationLink { HealthSettingsView() } label: { Label("Apple Health", systemImage: "heart.fill") }
                    NavigationLink { CloudSyncSettingsView() } label: { Label("iCloud Sync", systemImage: "icloud") }
                    NavigationLink { SharingSettingsView() } label: { Label("Sharing", systemImage: "square.and.arrow.up") }
                    NavigationLink { ShareCardSettingsView() } label: { Label("Share Cards", systemImage: "rectangle.on.rectangle.angled") }
                    NavigationLink { ExportDataView() } label: { Label("Export Data", systemImage: "square.and.arrow.up.on.square") }
                    NavigationLink { PrivacySettingsView() } label: { Label("Privacy & Security", systemImage: "lock.shield") }
                    NavigationLink { AboutSettingsView() } label: { Label("About", systemImage: "info.circle") }
                }
            }
            .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
            .navigationTitle("Options")
        }
    }
}

struct DataSourceSettingsView: View {
    @Environment(AppModel.self) private var appModel
    
    var body: some View {
        List {
            Section {
                ForEach(DataSource.allCases, id: \.rawValue) { source in
                    Button {
                        appModel.dataSourceIndex = source.rawValue
                    } label: {
                        HStack {
                            Text(source.label)
                                .foregroundStyle(.primary)
                            Spacer()
                            if appModel.selectedSource == source {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(appModel.selectedTheme.color)
                            }
                        }
                    }
                }
            } header: {
                Text("Choose Source")
            }
            
            if appModel.selectedSource == .nightscout {
                Section {
                    TextField("Nightscout URL", text: Binding(
                        get: { appModel.nightscoutURL },
                        set: { appModel.nightscoutURL = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    
                    SecureField("API Secret (optional)", text: Binding(
                        get: { appModel.nightscoutSecret },
                        set: { appModel.nightscoutSecret = $0 }
                    ))
                } header: {
                    Text("Nightscout Login")
                } footer: {
                    Text("Enter your Nightscout site URL, e.g. https://yoursite.herokuapp.com")
                }
            } else {
                Section {
                    TextField("Email", text: Binding(
                        get: { appModel.tidepoolEmail },
                        set: { appModel.tidepoolEmail = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    
                    SecureField("Password", text: Binding(
                        get: { appModel.tidepoolPassword },
                        set: { appModel.tidepoolPassword = $0 }
                    ))
                } header: {
                    Text("Tidepool Login")
                } footer: {
                    Text("Enter your Tidepool account email and password.")
                }
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Data Source")
    }
}
