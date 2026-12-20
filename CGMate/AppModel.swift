//
//  AppModel.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//


import Foundation
import SwiftUI
import UIKit
import WidgetKit
import UserNotifications
import FoundationModels

enum DataSource: Int, CaseIterable {
    case nightscout = 0
    case tidepool = 1
    
    var label: String {
        switch self {
        case .nightscout: return "Nightscout"
        case .tidepool: return "Tidepool"
        }
    }
}

enum AIProviderType: Int, CaseIterable, Identifiable {
    case appleIntelligence = 0
    case gemini = 1
    case openAI = 2
    case anthropic = 3
    
    var id: Int { rawValue }
    
    var label: String {
        switch self {
        case .appleIntelligence: return "Apple Intelligence"
        case .gemini: return "Google Gemini"
        case .openAI: return "OpenAI"
        case .anthropic: return "Anthropic Claude"
        }
    }
    
    var icon: String {
        switch self {
        case .appleIntelligence: return "apple.logo"
        case .gemini: return "sparkle"
        case .openAI: return "brain"
        case .anthropic: return "a.circle.fill"
        }
    }
    
    var needsAPIKey: Bool { self != .appleIntelligence }
}

enum MealPhotoSource: Int, CaseIterable, Identifiable {
    case usdaRefined = 0
    case aiOnly = 1
    case logMeal = 2
    
    var id: Int { rawValue }
    
    var label: String {
        switch self {
        case .usdaRefined: return "USDA Lookup"
        case .aiOnly: return "AI Estimate Only"
        case .logMeal: return "LogMeal"
        }
    }
}

enum AppTextSize: Int, CaseIterable {
    case extraSmall = 0
    case small = 1
    case medium = 2
    case large = 3
    case extraLarge = 4
    case extraExtraLarge = 5
    
    var dynamicTypeSize: DynamicTypeSize {
        switch self {
        case .extraSmall: return .small
        case .small: return .medium
        case .medium: return .large
        case .large: return .xLarge
        case .extraLarge: return .xxLarge
        case .extraExtraLarge: return .xxxLarge
        }
    }
    
    var label: String {
        switch self {
        case .extraSmall: return "Extra Small"
        case .small: return "Small"
        case .medium: return "Default"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        case .extraExtraLarge: return "XX Large"
        }
    }
}

@Observable
class AppModel {
    var conversations: [Conversation] = []
    var activeConversationID: UUID?
    var isInConversation: Bool = false
    // Set by the Live Activity "Ask Coach" button; opens a new chat.
    var pendingCoachOpen: Bool = false
    var pendingSnap: Bool = false
    var pendingCamera: Bool = false
    var nextPhotoIsLabel: Bool = false
    var labelFallbackRequest: Bool = false
    // Lets any screen ask ContentView to switch tabs.
    var tabRequest: AppTab? = nil
    
    var activeConversation: Conversation? {
        conversations.first { $0.id == activeConversationID }
    }
    
    var activeMessages: [ChatMessage] {
        activeConversation?.messages ?? []
    }
    
    var dataSourceIndex: Int = 0 {
        didSet { UserDefaults.standard.set(dataSourceIndex, forKey: "dataSourceIndex") }
    }
    var selectedSource: DataSource {
        DataSource(rawValue: dataSourceIndex) ?? .nightscout
    }
    
    var aiProviderIndex: Int = 0 {
        didSet { UserDefaults.standard.set(aiProviderIndex, forKey: "aiProviderIndex") }
    }
    var selectedProvider: AIProviderType {
        AIProviderType(rawValue: aiProviderIndex) ?? .appleIntelligence
    }
    
    var mealPhotoSourceIndex: Int = 0 {
        didSet { UserDefaults.standard.set(mealPhotoSourceIndex, forKey: "mealPhotoSourceIndex") }
    }
    var selectedMealPhotoSource: MealPhotoSource {
        MealPhotoSource(rawValue: mealPhotoSourceIndex) ?? .usdaRefined
    }
    
    // Secrets are stored in the Keychain, not UserDefaults.
    var geminiAPIKey: String = "" {
        didSet { KeychainStore.set(geminiAPIKey, for: "geminiAPIKey") }
    }
    var openAIAPIKey: String = "" {
        didSet { KeychainStore.set(openAIAPIKey, for: "openAIAPIKey") }
    }
    var anthropicAPIKey: String = "" {
        didSet { KeychainStore.set(anthropicAPIKey, for: "anthropicAPIKey") }
    }
    var usdaAPIKey: String = "" {
        didSet { KeychainStore.set(usdaAPIKey, for: "usdaAPIKey") }
    }
    var logMealAPIKey: String = "" {
        didSet { KeychainStore.set(logMealAPIKey, for: "logMealAPIKey") }
    }
    
    var nightscoutURL: String = "" {
        didSet { UserDefaults.standard.set(nightscoutURL, forKey: "nightscoutURL") }
    }
    var nightscoutSecret: String = "" {
        didSet { KeychainStore.set(nightscoutSecret, for: "nightscoutSecret") }
    }
    
    var tidepoolEmail: String = "" {
        didSet { UserDefaults.standard.set(tidepoolEmail, forKey: "tidepoolEmail") }
    }
    var tidepoolPassword: String = "" {
        didSet { KeychainStore.set(tidepoolPassword, for: "tidepoolPassword") }
    }
    
    var accentColorIndex: Int = 0 {
        didSet { UserDefaults.standard.set(accentColorIndex, forKey: "accentColorIndex") }
    }
    
    var appearanceModeIndex: Int = 0 {
        didSet { UserDefaults.standard.set(appearanceModeIndex, forKey: "appearanceModeIndex") }
    }
    
    var statsRangeDays: Int = 3 {
        didSet { UserDefaults.standard.set(statsRangeDays, forKey: "statsRangeDays") }
    }
    var selectedStatsRange: StatsRange {
        StatsRange(rawValue: statsRangeDays) ?? .threeDays
    }
    
    var dailySummaryNotificationsEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(dailySummaryNotificationsEnabled, forKey: "dailySummaryNotificationsEnabled")
            if dailySummaryNotificationsEnabled {
                scheduleDailySummaryNotification()
            } else {
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["dailySummary"])
            }
        }
    }
    var notificationHour: Int = 8 {
        didSet {
            UserDefaults.standard.set(notificationHour, forKey: "notificationHour")
            if dailySummaryNotificationsEnabled { scheduleDailySummaryNotification() }
        }
    }
    var notificationMinute: Int = 0 {
        didSet {
            UserDefaults.standard.set(notificationMinute, forKey: "notificationMinute")
            if dailySummaryNotificationsEnabled { scheduleDailySummaryNotification() }
        }
    }
    
    // App-wide text size (custom -/+ control, drives dynamicTypeSize)
    var textSizeIndex: Int = 2 {
        didSet { UserDefaults.standard.set(textSizeIndex, forKey: "textSizeIndex") }
    }
    var selectedTextSize: AppTextSize {
        AppTextSize(rawValue: textSizeIndex) ?? .medium
    }
    func increaseTextSize() {
        if textSizeIndex < AppTextSize.allCases.count - 1 { textSizeIndex += 1 }
    }
    func decreaseTextSize() {
        if textSizeIndex > 0 { textSizeIndex -= 1 }
    }
    
    // Live Activity, goals, insights, notification routing
    var liveActivityEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(liveActivityEnabled, forKey: "liveActivityEnabled")
            syncLiveActivity()
        }
    }
    var tirGoalPercent: Int = 70 {
        didSet {
            UserDefaults.standard.set(tirGoalPercent, forKey: "tirGoalPercent")
            syncLiveActivity()
        }
    }
    var weeklyInsightsText: String = "" {
        didSet { UserDefaults.standard.set(weeklyInsightsText, forKey: "weeklyInsightsText") }
    }
    var weeklyInsightsDate: Date? = nil {
        didSet { UserDefaults.standard.set(weeklyInsightsDate, forKey: "weeklyInsightsDate") }
    }
    var isGeneratingInsights: Bool = false
    var recapHighlight: Bool = false
    
    // 1D view: 0 = today so far, 1 = yesterday
    var singleDayOffset: Int = 0 {
        didSet {
            UserDefaults.standard.set(singleDayOffset, forKey: "singleDayOffset")
            recomputeStats()
        }
    }
    
    var recentEntries: [GlucoseEntry] = []
    var recentTreatments: [Treatment] = []
    var stats = GlucoseStats.empty
    @ObservationIgnored var lastLoadDate: Date? = nil
    @ObservationIgnored var lastLoadedRangeDays: Int = 0
    @ObservationIgnored var isLoadInFlight = false
    var pumpProfile: PumpProfile? = nil
    var deviceStatus: DeviceStatus? = nil
    var tidepoolPumpSettings: TidepoolPumpSettings? = nil
    
    var pumpSettingsSummary: String {
        switch selectedSource {
        case .nightscout: return pumpProfile?.summary ?? "No pump profile data available."
        case .tidepool: return tidepoolPumpSettings?.summary ?? "No pump settings available."
        }
    }
    var isLoadingNightscout: Bool = false
    var nightscoutStatusMessage: String = ""
    
    var isRefreshingFromOptions: Bool = false
    var refreshStatusMessage: String = ""
    
    // Saved so the summary survives app relaunches and isn't regenerated every time.
    var dailySummaryText: String = "" {
        didSet { UserDefaults.standard.set(dailySummaryText, forKey: "dailySummaryText") }
    }
    var dailySummaryDate: Date? = nil {
        didSet { UserDefaults.standard.set(dailySummaryDate, forKey: "dailySummaryDate") }
    }
    var isGeneratingSummary: Bool = false
    
    let widgetGroupID = "group.CGMate"
    
    var selectedTheme: ColorTheme {
        ColorTheme(rawValue: accentColorIndex) ?? .teal
    }
    
    var selectedAppearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceModeIndex) ?? .system
    }
    
    // Precomputed stats (see GlucoseStats.swift) — these used to re-scan every reading on each access.
    var glucoseTrend: String { stats.trend }
    var coefficientOfVariation: Double { stats.cv }
    var averageGlucoseByHour: [(hour: Int, average: Int)] { stats.hourly }
    var mealsLoggedPerDay: Double { stats.mealsPerDay }
    var longestFastingGap: String { stats.longestFast }
    var bolusToBasalRatio: String { stats.bolusBasalSplit }
    
    init() {
        accentColorIndex = UserDefaults.standard.integer(forKey: "accentColorIndex")
        appearanceModeIndex = UserDefaults.standard.integer(forKey: "appearanceModeIndex")
        dataSourceIndex = UserDefaults.standard.integer(forKey: "dataSourceIndex")
        aiProviderIndex = UserDefaults.standard.integer(forKey: "aiProviderIndex")
        mealPhotoSourceIndex = UserDefaults.standard.integer(forKey: "mealPhotoSourceIndex")
        geminiAPIKey = KeychainStore.load("geminiAPIKey")
        openAIAPIKey = KeychainStore.load("openAIAPIKey")
        anthropicAPIKey = KeychainStore.load("anthropicAPIKey")
        usdaAPIKey = KeychainStore.load("usdaAPIKey")
        logMealAPIKey = KeychainStore.load("logMealAPIKey")
        nightscoutURL = UserDefaults.standard.string(forKey: "nightscoutURL") ?? ""
        nightscoutSecret = KeychainStore.load("nightscoutSecret")
        tidepoolEmail = UserDefaults.standard.string(forKey: "tidepoolEmail") ?? ""
        tidepoolPassword = KeychainStore.load("tidepoolPassword")
        statsRangeDays = UserDefaults.standard.integer(forKey: "statsRangeDays")
        if statsRangeDays == 0 { statsRangeDays = 3 }
        dailySummaryNotificationsEnabled = UserDefaults.standard.bool(forKey: "dailySummaryNotificationsEnabled")
        let savedHour = UserDefaults.standard.integer(forKey: "notificationHour")
        notificationHour = UserDefaults.standard.object(forKey: "notificationHour") != nil ? savedHour : 8
        notificationMinute = UserDefaults.standard.integer(forKey: "notificationMinute")
        let savedTextSize = UserDefaults.standard.integer(forKey: "textSizeIndex")
        textSizeIndex = UserDefaults.standard.object(forKey: "textSizeIndex") != nil ? savedTextSize : 2
        dailySummaryText = UserDefaults.standard.string(forKey: "dailySummaryText") ?? ""
        dailySummaryDate = UserDefaults.standard.object(forKey: "dailySummaryDate") as? Date
        singleDayOffset = UserDefaults.standard.integer(forKey: "singleDayOffset") == 1 ? 1 : 0
        liveActivityEnabled = UserDefaults.standard.bool(forKey: "liveActivityEnabled")
        let savedGoal = UserDefaults.standard.integer(forKey: "tirGoalPercent")
        tirGoalPercent = savedGoal == 0 ? 70 : savedGoal
        weeklyInsightsText = UserDefaults.standard.string(forKey: "weeklyInsightsText") ?? ""
        weeklyInsightsDate = UserDefaults.standard.object(forKey: "weeklyInsightsDate") as? Date
        loadConversations()
    }
    
    func startNewConversation() {
        let convo = Conversation()
        conversations.insert(convo, at: 0)
        activeConversationID = convo.id
        saveConversations()
    }
    
    // Soft-deletes a conversation — marks it deletedAt rather than removing it, so it can
    // show up in the "Deleted" filter and be restored, matching iOS Messages' recently-deleted behavior.
    func deleteConversation(_ id: UUID) {
        if let index = conversations.firstIndex(where: { $0.id == id }) {
            conversations[index].deletedAt = Date()
        }
        if activeConversationID == id {
            activeConversationID = conversations.first { !$0.isArchived && $0.deletedAt == nil }?.id
        }
        saveConversations()
    }
    
    func restoreConversation(_ id: UUID) {
        if let index = conversations.firstIndex(where: { $0.id == id }) {
            conversations[index].deletedAt = nil
        }
        saveConversations()
    }
    
    func permanentlyDeleteConversation(_ id: UUID) {
        conversations.removeAll { $0.id == id }
        if activeConversationID == id {
            activeConversationID = conversations.first { !$0.isArchived && $0.deletedAt == nil }?.id
        }
        saveConversations()
    }
    
    func archiveConversation(_ id: UUID) {
        if let index = conversations.firstIndex(where: { $0.id == id }) {
            conversations[index].isArchived = true
        }
        if activeConversationID == id {
            activeConversationID = conversations.first { !$0.isArchived }?.id
        }
        saveConversations()
    }
    
    func unarchiveConversation(_ id: UUID) {
        if let index = conversations.firstIndex(where: { $0.id == id }) {
            conversations[index].isArchived = false
        }
        saveConversations()
    }
    
    // Generates a short 2-line AI summary of the conversation for the list preview, once it has
    // at least one exchange. Always runs on-device with Apple Intelligence, same as daily summaries.
    func generateConversationSummaryIfNeeded(for conversationID: UUID) async {
        guard let convo = conversations.first(where: { $0.id == conversationID }) else { return }
        guard convo.summary == nil else { return }
        
        let realMessages = convo.messages.filter { !$0.isThinking }
        guard realMessages.count >= 2 else { return }
        
        let transcript = realMessages.prefix(12).map { msg -> String in
            let speaker = msg.isFromUser ? "User" : "Assistant"
            if let mealName = msg.mealName {
                return "\(speaker): [Meal logged: \(mealName)]"
            }
            return "\(speaker): \(msg.text.isEmpty ? "[photo]" : msg.text)"
        }.joined(separator: "\n")
        
        do {
            let summary = try await respondUsingAppleIntelligence(
                instructions: "You write extremely brief 1-2 sentence summaries of a diabetes assistant conversation for a chat list preview. Focus on what was discussed or logged. Maximum 20 words, no preamble, plain text only.",
                prompt: transcript
            )
            await MainActor.run {
                if let index = self.conversations.firstIndex(where: { $0.id == conversationID }) {
                    self.conversations[index].summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.saveConversations()
                }
            }
        } catch {
            // Silently skip — the row just falls back to showing the last message preview.
        }
    }
    
    func saveConversations() {
        let encoder = JSONEncoder()
        let storedList: [StoredConversation] = conversations.map { StoredConversation(from: $0) }
        if let data = try? encoder.encode(storedList) {
            UserDefaults.standard.set(data, forKey: "savedConversations")
        }
    }
    
    func loadConversations() {
        guard let data = UserDefaults.standard.data(forKey: "savedConversations"),
              let stored = try? JSONDecoder().decode([StoredConversation].self, from: data) else {
            startNewConversation()
            return
        }
        conversations = stored.map { $0.toConversation() }
        activeConversationID = conversations.first { !$0.isArchived && $0.deletedAt == nil }?.id
        if conversations.isEmpty { startNewConversation() }
    }
    
    func saveWidgetSnapshot() {
        guard let latest = recentEntries.max(by: { $0.date < $1.date }) else { return }
        let defaults = UserDefaults(suiteName: widgetGroupID)
        defaults?.set(latest.sgv, forKey: "widgetGlucose")
        defaults?.set(GlucoseUnit.isMmol, forKey: "widgetUnitMmol")
        defaults?.set(latest.date, forKey: "widgetDate")
        defaults?.set(glucoseTrend, forKey: "widgetTrend")
        defaults?.set(accentColorIndex, forKey: "widgetColorIndex")
        let todayStart = Calendar.current.startOfDay(for: Date())
        defaults?.set(tirToday?.percent ?? 0, forKey: "widgetTIRToday")
        defaults?.set(tirLast7Days?.percent ?? 0, forKey: "widgetTIRWeek")
        defaults?.set(tirGoalPercent, forKey: "widgetGoal")
        defaults?.set(LowEpisodes.count(in: recentEntries.filter { $0.date >= todayStart }), forKey: "widgetLows")
        GlucoseAlerts.evaluate(entries: recentEntries, trend: glucoseTrend)
        defaults?.set(recentTreatments.filter { ($0.carbs ?? 0) >= 10 }.map(\.date).max(), forKey: "widgetLastMeal")
        defaults?.set(MealReminders.slots.map { AlertDefaults.int("mealRemindTime-\($0.key)", $0.defaultMinutes) }, forKey: "widgetMealSlots")
        WatchBridge.shared.push(from: self)
        WidgetPrefs.sync(entries: recentEntries)
        WidgetCenter.shared.reloadAllTimelines()
        syncLiveActivity()
    }
    
    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                if granted {
                    self.dailySummaryNotificationsEnabled = true
                } else {
                    self.dailySummaryNotificationsEnabled = false
                }
            }
        }
    }
    
    func scheduleDailySummaryNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["dailySummary"])
        
        let content = UNMutableNotificationContent()
        content.title = "CGMate"
        content.body = "Tap for yesterday's stats"
        content.sound = .default
        
        var dateComponents = DateComponents()
        dateComponents.hour = notificationHour
        dateComponents.minute = notificationMinute
        
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(identifier: "dailySummary", content: content, trigger: trigger)
        
        center.add(request)
    }
    
    // Updates the pending notification body with the latest generated summary text,
    // so the push the user receives actually contains the AI recap rather than a generic line.
    func updateNotificationContent(with summaryText: String) {
        guard dailySummaryNotificationsEnabled else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["dailySummary"])
        
        let content = UNMutableNotificationContent()
        content.title = "CGMate — Daily Recap"
        content.body = summaryText.isEmpty ? "Tap for yesterday's stats" : summaryText
        content.sound = .default
        
        var dateComponents = DateComponents()
        dateComponents.hour = notificationHour
        dateComponents.minute = notificationMinute
        
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(identifier: "dailySummary", content: content, trigger: trigger)
        center.add(request)
    }
    
    // Always fetches (pull-to-refresh, range changes, Options buttons).
    func loadData() async {
        if isLoadInFlight { return }
        isLoadInFlight = true
        defer { isLoadInFlight = false }
        Task { await flushPendingLogs() }
        await fetchAllData()
        CoachNotifications.syncWeekly()
    }
    
    // Used by screen .task blocks so switching tabs doesn't refetch everything every time.
    func loadDataIfStale(maxAge: TimeInterval = 60) async {
        if isLoadInFlight { return }
        if let last = lastLoadDate,
           lastLoadedRangeDays == statsRangeDays,
           !recentEntries.isEmpty,
           Date().timeIntervalSince(last) < maxAge { syncLiveActivity(); return }
        await loadData()
    }
    
    private func fetchAllData() async {
        await MainActor.run {
            self.isLoadingNightscout = true
            self.isRefreshingFromOptions = true
            self.nightscoutStatusMessage = "Connecting..."
            self.refreshStatusMessage = "Refreshing..."
        }
        
        let days = statsRangeDays
        // Always load at least a week so the goal rings, Live Activity and daily recap have data.
        let fetchDays = max(days, 14)
        let window = statsWindow
        if DemoMode.enabled {
            await loadDemoData(days: fetchDays, window: window)
            return
        }
        
        switch selectedSource {
        case .nightscout:
            guard !nightscoutURL.isEmpty else {
                await MainActor.run {
                    self.isLoadingNightscout = false
                    self.isRefreshingFromOptions = false
                    self.nightscoutStatusMessage = "Please enter a Nightscout URL first."
                    self.refreshStatusMessage = "No Nightscout URL set. Add one under Data Source."
                }
                return
            }
            let client = NightscoutClient(baseURL: nightscoutURL, apiSecret: nightscoutSecret)
            do {
                async let entriesTask = client.fetchEntries(days: fetchDays)
                async let treatmentsTask = client.fetchTreatments(days: fetchDays)
                async let profileTask = client.fetchProfile()
                async let statusTask = client.fetchDeviceStatus()
                let entries = try await entriesTask
                let treatments = (try? await treatmentsTask) ?? []
                let profile = try? await profileTask
                let status = try? await statusTask
                let computed = await Task.detached(priority: .userInitiated) {
                    GlucoseStats.compute(entries: entries, treatments: treatments, rangeDays: days, windowStart: window.start, windowEnd: window.end)
                }.value
                await MainActor.run {
                    self.recentEntries = entries
                    self.recentTreatments = treatments
                    self.stats = computed
                    self.pumpProfile = profile ?? nil
                    self.deviceStatus = status ?? nil
                    self.tidepoolPumpSettings = nil
                    self.lastLoadDate = Date()
                    self.lastLoadedRangeDays = days
                    self.isLoadingNightscout = false
                    self.isRefreshingFromOptions = false
                    self.nightscoutStatusMessage = "Connected! Found \(entries.count) readings and \(treatments.count) treatments."
                    self.refreshStatusMessage = "Updated just now — \(entries.count) readings."
                    self.saveWidgetSnapshot()
                }
            } catch {
                await MainActor.run {
                    self.isLoadingNightscout = false
                    self.isRefreshingFromOptions = false
                    self.nightscoutStatusMessage = "Connection failed: \(error.localizedDescription)"
                    self.refreshStatusMessage = "Refresh failed: \(error.localizedDescription)"
                }
            }
            
        case .tidepool:
            guard !tidepoolEmail.isEmpty else {
                await MainActor.run {
                    self.isLoadingNightscout = false
                    self.isRefreshingFromOptions = false
                    self.nightscoutStatusMessage = "Please enter your Tidepool email first."
                    self.refreshStatusMessage = "No Tidepool email set. Add one under Data Source."
                }
                return
            }
            let client = TidepoolClient(email: tidepoolEmail, password: tidepoolPassword)
            do {
                try await client.login()
                async let entriesTask = client.fetchEntries(daysBack: fetchDays)
                async let insulinTask = client.fetchInsulinData(daysBack: fetchDays)
                async let settingsTask = client.fetchPumpSettings()
                let entries = try await entriesTask
                let insulinTreatments = try await insulinTask
                let settings = try? await settingsTask
                let computed = await Task.detached(priority: .userInitiated) {
                    GlucoseStats.compute(entries: entries, treatments: insulinTreatments, rangeDays: days, windowStart: window.start, windowEnd: window.end)
                }.value
                await MainActor.run {
                    self.recentEntries = entries
                    self.recentTreatments = insulinTreatments
                    self.stats = computed
                    self.pumpProfile = nil
                    self.deviceStatus = nil
                    self.tidepoolPumpSettings = settings
                    self.lastLoadDate = Date()
                    self.lastLoadedRangeDays = days
                    self.isLoadingNightscout = false
                    self.isRefreshingFromOptions = false
                    self.nightscoutStatusMessage = "Connected to Tidepool! Found \(entries.count) readings and \(insulinTreatments.count) insulin records."
                    self.refreshStatusMessage = "Updated just now — \(entries.count) readings."
                    self.saveWidgetSnapshot()
                }
            } catch {
                await MainActor.run {
                    self.isLoadingNightscout = false
                    self.isRefreshingFromOptions = false
                    self.nightscoutStatusMessage = "Tidepool connection failed: \(error.localizedDescription)"
                    self.refreshStatusMessage = "Refresh failed: \(error.localizedDescription)"
                }
            }
        }
    }
    
    func generateDailySummaryIfNeeded(forceRegenerate: Bool = false) async {
        let today = Calendar.current.startOfDay(for: Date())
        if !forceRegenerate, let lastDate = dailySummaryDate, Calendar.current.isDate(lastDate, inSameDayAs: today), !dailySummaryText.isEmpty {
            return
        }
        
        await MainActor.run { self.isGeneratingSummary = true }
        
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today) ?? today
        let yesterdayEntries = recentEntries.filter {
            Calendar.current.isDate($0.date, inSameDayAs: yesterday)
        }
        let yesterdayTreatments = recentTreatments.filter {
            Calendar.current.isDate($0.date, inSameDayAs: yesterday)
        }
        
        guard !yesterdayEntries.isEmpty else {
            await MainActor.run {
                self.dailySummaryText = "No data logged yesterday yet."
                self.dailySummaryDate = today
                self.isGeneratingSummary = false
                self.updateNotificationContent(with: self.dailySummaryText)
            }
            return
        }
        
        let avg = yesterdayEntries.reduce(0) { $0 + $1.sgv } / yesterdayEntries.count
        let high = yesterdayEntries.map { $0.sgv }.max() ?? 0
        let low = yesterdayEntries.map { $0.sgv }.min() ?? 0
        let totalCarbs = yesterdayTreatments.reduce(0.0) { $0 + ($1.carbs ?? 0) }
        let totalInsulin = yesterdayTreatments.reduce(0.0) { $0 + ($1.insulin ?? 0) }
        
        let prompt = """
        Summarize yesterday's diabetes data in 2-3 short, warm, caregiver-friendly sentences. 
        Average glucose: \(avg) mg/dL. High: \(high). Low: \(low). Total carbs: \(totalCarbs)g. Total insulin: \(totalInsulin)u.
        """
        
        do {
            let response = try await respondUsingAppleIntelligence(
                instructions: "You write brief, encouraging 2-3 sentence daily health recaps. No medical advice, just a friendly summary.",
                prompt: prompt
            )
            await MainActor.run {
                self.dailySummaryText = response
                self.dailySummaryDate = today
                self.isGeneratingSummary = false
                self.updateNotificationContent(with: response)
            }
        } catch {
            await MainActor.run {
                self.dailySummaryText = "Yesterday: average \(avg) mg/dL, high \(high), low \(low), \(Int(totalCarbs))g carbs, \(String(format: "%.1f", totalInsulin))u insulin. (Apple Intelligence summaries need a supported device with Apple Intelligence turned on.)"
                self.isGeneratingSummary = false
            }
        }
    }
    
    var isAppleIntelligenceAvailable: Bool {
        SystemLanguageModel.default.availability == .available
    }

    // Summaries (daily recap, conversation previews) always use on-device Apple Intelligence,
    // regardless of the provider chosen for chat, coach and insights. Nothing leaves the phone.
    func respondUsingAppleIntelligence(instructions: String, prompt: String) async throws -> String {
        guard isAppleIntelligenceAvailable else {
            throw NSError(domain: "CGMate", code: 30, userInfo: [NSLocalizedDescriptionKey: "Apple Intelligence isn't available on this device right now."])
        }
        let session = LanguageModelSession(instructions: instructions + AIContext.suffix)
        let response = try await session.respond(to: prompt)
        return response.content
    }

    func respondUsingSelectedProvider(instructions: String, prompt: String) async throws -> String {
        if selectedProvider != .appleIntelligence { try AIConsent.requireThirdParty() }
        let instructions = instructions + AIContext.suffix
        switch selectedProvider {
        case .appleIntelligence:
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt)
            return response.content
        case .gemini:
            guard !geminiAPIKey.isEmpty else {
                throw NSError(domain: "CGMate", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing Gemini API key. Add it in AI Provider settings."])
            }
            return try await GeminiClient(apiKey: geminiAPIKey).generate(instructions: instructions, prompt: prompt)
        case .openAI:
            guard !openAIAPIKey.isEmpty else {
                throw NSError(domain: "CGMate", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing OpenAI API key. Add it in AI Provider settings."])
            }
            return try await OpenAIClient(apiKey: openAIAPIKey).generate(instructions: instructions, prompt: prompt)
        case .anthropic:
            guard !anthropicAPIKey.isEmpty else {
                throw NSError(domain: "CGMate", code: 3, userInfo: [NSLocalizedDescriptionKey: "Missing Anthropic API key. Add it in AI Provider settings."])
            }
            return try await AnthropicClient(apiKey: anthropicAPIKey).generate(instructions: instructions, prompt: prompt)
        }
    }
    
    func analyzeMealPhoto(imageData: Data, userNote userNoteIn: String) async throws -> [MealItem] {
        try await analyzeMealPhotos(images: [imageData], userNote: userNoteIn)
    }

    func analyzeMealPhotos(images: [Data], userNote userNoteIn: String) async throws -> [MealItem] {
        guard let firstImage = images.first else {
            throw NSError(domain: "CGMate", code: 9, userInfo: [NSLocalizedDescriptionKey: "No meal photo provided."])
        }
        try AIConsent.requireThirdParty()
        let isLabel = nextPhotoIsLabel
        nextPhotoIsLabel = false
        let mode = MealPrompt.takeMode()
        let special = isLabel || mode != nil
        let prefix = isLabel ? LabelScan.instruction : (mode?.instruction ?? "")
        let userNote = prefix + userNoteIn + (special ? "" : mealHistoryContext() + MealPrompt.extras)
        if selectedMealPhotoSource == .logMeal {
            if special {
                throw NSError(domain: "CGMate", code: 21, userInfo: [NSLocalizedDescriptionKey: "Label, menu and leftover scanning need Gemini, OpenAI, or Anthropic selected in AI Provider settings."])
            }
            guard !logMealAPIKey.isEmpty else {
                throw NSError(domain: "CGMate", code: 20, userInfo: [NSLocalizedDescriptionKey: "Missing LogMeal API token. Add it in AI Provider settings."])
            }
            let result = try await LogMealClient(token: logMealAPIKey).analyzeMealPhoto(imageData: firstImage)
            return [MealItem(foodName: result.foodName, portionGrams: 0, carbs: result.carbs, protein: result.protein, fat: result.fat, fiber: 0)]
        }
        
        let rawJSON: String
        
        switch selectedProvider {
        case .appleIntelligence:
            throw NSError(domain: "CGMate", code: 10, userInfo: [NSLocalizedDescriptionKey: "Photo analysis needs Gemini, OpenAI, Anthropic, or LogMeal selected in AI Provider settings, since Apple Intelligence can't analyze photos yet."])
        case .gemini:
            guard !geminiAPIKey.isEmpty else {
                throw NSError(domain: "CGMate", code: 11, userInfo: [NSLocalizedDescriptionKey: "Missing Gemini API key."])
            }
            rawJSON = try await GeminiClient(apiKey: geminiAPIKey).analyzeMealPhotos(images: images, userNote: userNote)
        case .openAI:
            guard !openAIAPIKey.isEmpty else {
                throw NSError(domain: "CGMate", code: 12, userInfo: [NSLocalizedDescriptionKey: "Missing OpenAI API key."])
            }
            rawJSON = try await OpenAIClient(apiKey: openAIAPIKey).analyzeMealPhotos(images: images, userNote: userNote)
        case .anthropic:
            guard !anthropicAPIKey.isEmpty else {
                throw NSError(domain: "CGMate", code: 13, userInfo: [NSLocalizedDescriptionKey: "Missing Anthropic API key."])
            }
            rawJSON = try await AnthropicClient(apiKey: anthropicAPIKey).analyzeMealPhotos(images: images, userNote: userNote)
        }
        
        guard let items = MealPhotoAnalysis.parse(from: rawJSON), !items.isEmpty else {
            throw NSError(domain: "CGMate", code: 14, userInfo: [NSLocalizedDescriptionKey: "Couldn't understand the photo analysis result."])
        }
        
        guard selectedMealPhotoSource == .usdaRefined, !special else {
            return items
        }
        
        let usdaClient = USDAClient(apiKey: usdaAPIKey)
        var refinedItems: [MealItem] = []
        for item in items {
            if let nutrition = try? await usdaClient.lookupNutrition(foodName: item.foodName, portionGrams: item.portionGrams) ?? nil {
                refinedItems.append(MealItem(foodName: nutrition.foodDescription, portionGrams: item.portionGrams, carbs: nutrition.carbs, protein: nutrition.protein, fat: nutrition.fat, fiber: nutrition.fiber))
            } else {
                refinedItems.append(item)
            }
        }
        return refinedItems
    }
    
    static func extractRecipeURL(from text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.firstMatch(in: text, options: [], range: range)?.url
    }

    func analyzeRecipeURL(_ url: URL, userNote: String) async throws -> [MealItem] {
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw URLError(.cannotDecodeContentData)
        }
        let stripped = html
            .replacingOccurrences(of: "(?is)<script[^>]*>.*?</script>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "(?is)<style[^>]*>.*?</style>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let snippet = String(stripped.prefix(6000))
        let instructions = """
        You are a diabetes nutrition estimator. Extract the meal/recipe and estimate nutrition PER SERVING. Respond ONLY with valid JSON:
        {"items": [{"foodName": "string", "portionGrams": number, "carbs": number, "protein": number, "fat": number, "fiber": number}]}
        """
        let prompt = "User note: \(userNote)\n\nRecipe page text:\n\(snippet)"
        let raw = try await respondUsingSelectedProvider(instructions: instructions, prompt: prompt)
        guard let items = MealPhotoAnalysis.parse(from: raw), !items.isEmpty else {
            throw NSError(domain: "CGMate", code: 15, userInfo: [NSLocalizedDescriptionKey: "Could not parse recipe nutrition."])
        }
        return items
    }

    func lookupBarcode(_ barcode: String) async throws -> MealItem {
        guard let item = try await OpenFoodFactsClient().lookupProduct(barcode: barcode) else {
            throw NSError(domain: "CGMate", code: 30, userInfo: [NSLocalizedDescriptionKey: "No product found for that barcode."])
        }
        return item
    }
    
    // Handles a scanned barcode the same way sendMessage handles a photo: adds a user message,
    // shows a thinking bubble, looks up the product via OpenFoodFacts, then swaps the thinking
    // bubble for a MealCard populated with the looked-up nutrition info.
    func sendBarcodeMessage(_ barcode: String) async {
        guard let convoID = activeConversationID else { return }
        
        let userMessage = ChatMessage(text: "Scanned barcode: \(barcode)", isFromUser: true)
        await MainActor.run {
            if let index = conversations.firstIndex(where: { $0.id == convoID }) {
                conversations[index].messages.append(userMessage)
                if conversations[index].title == "New Conversation" {
                    conversations[index].title = "Scanned Item"
                }
            }
        }
        
        let thinkingMessage = ChatMessage(text: "", isFromUser: false, isThinking: true)
        await MainActor.run {
            if let index = conversations.firstIndex(where: { $0.id == convoID }) {
                conversations[index].messages.append(thinkingMessage)
            }
        }
        
        do {
            let item = try await lookupBarcode(barcode)
            await MainActor.run {
                if let index = conversations.firstIndex(where: { $0.id == convoID }),
                   let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                    var updated = conversations[index].messages[msgIndex]
                    updated.text = ""
                    updated.isThinking = false
                    updated.mealName = item.foodName
                    updated.mealCarbs = item.carbs
                    updated.mealProtein = item.protein
                    updated.mealFat = item.fat
                    updated.mealFiber = item.fiber
                    updated.mealItems = [item]
                    conversations[index].messages[msgIndex] = updated
                }
                saveConversations()
            }
            Task { await self.generateConversationSummaryIfNeeded(for: convoID) }
        } catch {
            await MainActor.run {
                if let index = conversations.firstIndex(where: { $0.id == convoID }),
                   let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                    conversations[index].messages[msgIndex] = ChatMessage(text: "Sorry, I couldn't find that product: \(error.localizedDescription)", isFromUser: false)
                    if LabelScan.enabled && MealPrefs.barcodeFallback { labelFallbackRequest = true }
                }
                saveConversations()
            }
        }
    }
    
    func sendMessage(_ text: String, imageData: Data? = nil, extraImages: [Data] = []) async {
        guard let convoID = activeConversationID else { return }
        let allImages = ([imageData].compactMap { $0 }) + extraImages
        
        let userMessage = ChatMessage(text: text, isFromUser: true, imageData: allImages.first)
        await MainActor.run {
            if let index = conversations.firstIndex(where: { $0.id == convoID }) {
                conversations[index].messages.append(userMessage)
                if conversations[index].title == "New Conversation" && !text.isEmpty {
                    conversations[index].title = String(text.prefix(30))
                }
            }
        }
        
        let thinkingMessage = ChatMessage(text: "", isFromUser: false, isThinking: true)
        await MainActor.run {
            if let index = conversations.firstIndex(where: { $0.id == convoID }) {
                conversations[index].messages.append(thinkingMessage)
            }
        }
        
        if allImages.isEmpty, selectedProvider != .appleIntelligence, !AIConsent.granted {
            await MainActor.run {
                if let index = conversations.firstIndex(where: { $0.id == convoID }),
                   let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                    conversations[index].messages[msgIndex] = ChatMessage(text: AIConsent.ConsentError().errorDescription ?? "", isFromUser: false)
                }
            }
            return
        }
        
        let instructions = """
        You are a helpful, warm assistant for someone managing diabetes with a CGM system. \
        Use the getRecentGlucose and getRecentTreatments tools whenever the user asks about their sugar, trends, or logged carbs/insulin. \
        Use the logTreatment tool whenever the user asks you to log, save, or record carbs or insulin, for example "log 20 carbs and 2 units". \
        Use the getPumpProfile tool whenever the user asks about basal rates, insulin-to-carb ratio, insulin sensitivity factor, target range, or asks for improvement tips based on their settings. \
        Always confirm back to the user exactly what was logged. \
        Keep answers short, clear, and caregiver-friendly. \
        Known pump settings: \(pumpSettingsSummary)\(AIContext.suffix)
        """
        
        if !allImages.isEmpty {
            do {
                let items = try await analyzeMealPhotos(images: allImages, userNote: text)
                let totalCarbs = items.reduce(0.0) { $0 + $1.carbs }
                let totalProtein = items.reduce(0.0) { $0 + $1.protein }
                let totalFat = items.reduce(0.0) { $0 + $1.fat }
                let totalFiber = items.reduce(0.0) { $0 + $1.fiber }
                let combinedName = items.map { $0.foodName }.joined(separator: ", ")
                
                await MainActor.run {
                    if let index = conversations.firstIndex(where: { $0.id == convoID }),
                       let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                        var updated = conversations[index].messages[msgIndex]
                        updated.text = MealPrompt.lastWasMenu ? MealMenu.marker : ""
                        updated.isThinking = false
                        updated.mealName = combinedName
                        updated.mealCarbs = totalCarbs
                        updated.mealProtein = totalProtein
                        updated.mealFat = totalFat
                        updated.mealFiber = totalFiber
                        updated.mealItems = items
                        updated.imageData = imageData
                        conversations[index].messages[msgIndex] = updated
                    }
                    saveConversations()
                }
                Task { await self.generateConversationSummaryIfNeeded(for: convoID) }
            } catch {
                await MainActor.run {
                    if let index = conversations.firstIndex(where: { $0.id == convoID }),
                       let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                        conversations[index].messages[msgIndex] = ChatMessage(text: "Sorry, I couldn't analyze that photo: \(error.localizedDescription)", isFromUser: false)
                    }
                    saveConversations()
                }
            }
            return
        }

        // Recipe URL extraction: if the user pastes an http(s) recipe link, fetch its text and estimate per-serving carbs.
        if let recipeURL = Self.extractRecipeURL(from: text) {
            do {
                let items = try await analyzeRecipeURL(recipeURL, userNote: text)
                let totalCarbs = items.reduce(0.0) { $0 + $1.carbs }
                let totalProtein = items.reduce(0.0) { $0 + $1.protein }
                let totalFat = items.reduce(0.0) { $0 + $1.fat }
                let totalFiber = items.reduce(0.0) { $0 + $1.fiber }
                let combinedName = items.map { $0.foodName }.joined(separator: ", ")

                await MainActor.run {
                    if let index = conversations.firstIndex(where: { $0.id == convoID }),
                       let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                        var updated = conversations[index].messages[msgIndex]
                        updated.text = ""
                        updated.isThinking = false
                        updated.mealName = combinedName
                        updated.mealCarbs = totalCarbs
                        updated.mealProtein = totalProtein
                        updated.mealFat = totalFat
                        updated.mealFiber = totalFiber
                        updated.mealItems = items
                        conversations[index].messages[msgIndex] = updated
                    }
                    saveConversations()
                }
                Task { await self.generateConversationSummaryIfNeeded(for: convoID) }
                return
            } catch {
                // Fall through to normal AI chat if URL isn't a readable recipe page.
            }
        }
        
        if selectedProvider == .appleIntelligence {
            let tools: [any Tool] = [
                GetGlucoseTool(appModel: self),
                GetTreatmentsTool(appModel: self),
                LogTreatmentTool(appModel: self),
                GetPumpProfileTool(appModel: self)
            ]
            let session = LanguageModelSession(tools: tools, instructions: instructions)
            do {
                let response = try await session.respond(to: text)
                await MainActor.run {
                    if let index = conversations.firstIndex(where: { $0.id == convoID }),
                       let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                        conversations[index].messages[msgIndex] = ChatMessage(text: response.content, isFromUser: false)
                    }
                    saveConversations()
                }
                Task { await self.generateConversationSummaryIfNeeded(for: convoID) }
            } catch {
                await MainActor.run {
                    if let index = conversations.firstIndex(where: { $0.id == convoID }),
                       let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                        conversations[index].messages[msgIndex] = ChatMessage(text: "Sorry, I couldn't process that: \(error.localizedDescription)", isFromUser: false)
                    }
                    saveConversations()
                }
            }
        } else {
            let contextPrompt = "Recent average glucose context and pump settings are in your instructions. User question: \(text)"
            do {
                let response = try await respondUsingSelectedProvider(instructions: instructions, prompt: contextPrompt)
                await MainActor.run {
                    if let index = conversations.firstIndex(where: { $0.id == convoID }),
                       let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                        conversations[index].messages[msgIndex] = ChatMessage(text: response, isFromUser: false)
                    }
                    saveConversations()
                }
                Task { await self.generateConversationSummaryIfNeeded(for: convoID) }
            } catch {
                await MainActor.run {
                    if let index = conversations.firstIndex(where: { $0.id == convoID }),
                       let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinkingMessage.id }) {
                        conversations[index].messages[msgIndex] = ChatMessage(text: "Sorry, I couldn't process that: \(error.localizedDescription)", isFromUser: false)
                    }
                    saveConversations()
                }
            }
        }
    }
}
