//
//  CloudSync.swift
//  CGMate
//
//  Optional iCloud sync for your journal, meal library, settings and meal photos.
//  Text data uses iCloud key-value storage. Photos use the app's iCloud Drive folder.
//

import SwiftUI

@Observable
final class CloudSync {
    static let shared = CloudSync()
    static let enabledKey = "iCloudSyncEnabled"

    static let settingKeys: [String] = [
        "glucoseUnit", "weightUnit", "heightUnit",
        "accentColorIndex", "aiProviderIndex", "alertHighAt", "alertHighEnabled", "alertLowAt", "alertLowEnabled",
        "appearanceModeIndex", "coachDetail", "dailySummaryNotificationsEnabled",
        "homeShowQuickActions", "homeShowSummary", "homeShowTIRGoal",
        "homeStatAvg", "homeStatCarbs", "homeStatInsulin", "homeStatTIR", "liveActivityEnabled", "mealPhotoSourceIndex",
        "netCarbs", "notificationHour", "notificationMinute", "showGI", "statsRangeDays", "statsShowAvg", "statsShowCV",
        "statsShowFast", "statsShowHigh", "statsShowLow", "statsShowMeals", "statsShowSplit", "statsShowTIR", "textSizeIndex",
        "watchChartHours", "watchDirectRefresh", "watchShowArrow", "widgetColorIndex"
    ]
    // Only appearance and layout preferences are synced. Health information (journal, meals, photos,
    // profile, glucose targets) is deliberately kept out of iCloud.

    private let store = NSUbiquitousKeyValueStore.default
    private let defaults = UserDefaults.standard
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var pushTask: Task<Void, Never>?
    private var observing = false

    var status = "Off"
    var lastSync: Date?
    private(set) var photoFolder: URL?

    init() {
        defaults.removeObject(forKey: "iCloudPhotoFolder")
    }

    var enabled: Bool { defaults.bool(forKey: Self.enabledKey) }
    static var signedIn: Bool { FileManager.default.ubiquityIdentityToken != nil }

    @MainActor
    func setEnabled(_ on: Bool) {
        defaults.set(on, forKey: Self.enabledKey)
        if on { start() } else { status = "Off" }
    }

    @MainActor
    func start() {
        guard enabled else { return }
        guard Self.signedIn else {
            status = "Sign in to iCloud in the Settings app to sync."
            return
        }
        if !observing {
            observing = true
            NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.pull() }
            }
        }
        store.synchronize()
        purgeHealthData()
        pull()
        pushAll()
    }

    // MARK: Photos folder

    // Removes anything health-related that an earlier version may have put in iCloud key-value storage.
    private func purgeHealthData() {
        store.removeObject(forKey: "sync.journal")
        store.removeObject(forKey: "sync.library")
        store.removeObject(forKey: "sync.tombstones")
    }

    @MainActor
    private func resolveContainer() {
        Task.detached {
            let base = FileManager.default.url(forUbiquityContainerIdentifier: nil)
            await MainActor.run {
                guard let base else {
                    self.status = "Synced, but iCloud Drive is not available for CGMate. Photos stay on this device."
                    return
                }
                let folder = base.appendingPathComponent("Documents/MealPhotos")
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                self.photoFolder = folder
                self.defaults.set(folder.path, forKey: "iCloudPhotoFolder")
                self.migratePhotos()
            }
        }
    }

    func migratePhotos() {
        guard let cloud = photoFolder else { return }
        let local = MealJournal.shared.folder
        let files = (try? FileManager.default.contentsOfDirectory(atPath: local.path)) ?? []
        for file in files where !FileManager.default.fileExists(atPath: cloud.appendingPathComponent(file).path) {
            try? FileManager.default.copyItem(at: local.appendingPathComponent(file), to: cloud.appendingPathComponent(file))
        }
    }

    // MARK: Deletions

    private func tombstones() -> [String: Double] {
        defaults.dictionary(forKey: "syncTombstones") as? [String: Double] ?? [:]
    }

    func recordDeletion(kind: String, id: UUID) {
        var tomb = tombstones()
        tomb[kind + ":" + id.uuidString] = Date().timeIntervalSince1970
        defaults.set(tomb, forKey: "syncTombstones")
        schedulePush()
    }

    // MARK: Push

    func schedulePush() {
        guard enabled else { return }
        Task { @MainActor in
            pushTask?.cancel()
            pushTask = Task {
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { pushAll() }
            }
        }
    }

    func settingsDictionary() -> [String: Any] {
        var result: [String: Any] = [:]
        for key in Self.settingKeys {
            if let value = defaults.object(forKey: key) { result[key] = value }
        }
        return result
    }

    @MainActor
    func pushAll() {
        guard enabled, Self.signedIn else { return }

        purgeHealthData()

        let snapshot = settingsDictionary()
        let last = defaults.dictionary(forKey: "syncSettingsSnapshot")
        if last == nil || !(snapshot as NSDictionary).isEqual(to: last!) {
            let stamp = Date().timeIntervalSince1970
            store.set(snapshot, forKey: "sync.settings")
            store.set(stamp, forKey: "sync.settingsStamp")
            defaults.set(snapshot, forKey: "syncSettingsSnapshot")
            defaults.set(stamp, forKey: "syncSettingsLocalStamp")
        }

        store.synchronize()
        lastSync = Date()
        if status != "Off" { status = "Up to date" }
    }

    // MARK: Pull

    // Settings from another device win the first time this device joins, and whenever they are newer.
    @discardableResult
    func applySettingsIfNewer() -> Bool {
        guard enabled else { return false }
        let cloudStamp = store.double(forKey: "sync.settingsStamp")
        let localStamp = defaults.double(forKey: "syncSettingsLocalStamp")
        guard cloudStamp > localStamp, let dict = store.dictionary(forKey: "sync.settings") else { return false }
        for (key, value) in dict where Self.settingKeys.contains(key) {
            defaults.set(value, forKey: key)
        }
        defaults.set(settingsDictionary(), forKey: "syncSettingsSnapshot")
        defaults.set(cloudStamp, forKey: "syncSettingsLocalStamp")
        return true
    }

    @MainActor
    func pull() {
        guard enabled else { return }
        if applySettingsIfNewer() {
            status = "Settings updated from another device. Restart CGMate to apply them."
        }

        if false, let data = store.data(forKey: "sync.journal"), let remote = try? decoder.decode([JournalEntry].self, from: data) {
            let tomb = tombstones()
            var map: [UUID: JournalEntry] = [:]
            for entry in MealJournal.shared.entries { map[entry.id] = entry }
            for entry in remote {
                if let local = map[entry.id] {
                    if (entry.modified ?? entry.date) > (local.modified ?? local.date) { map[entry.id] = entry }
                } else {
                    map[entry.id] = entry
                }
            }
            MealJournal.shared.applySynced(map.values.filter { tomb["journal:" + $0.id.uuidString] == nil })
        }

        if false, let data = store.data(forKey: "sync.library"), let tomb = Optional(tombstones()), let remote = try? decoder.decode([SavedMeal].self, from: data) {
            var map: [UUID: SavedMeal] = [:]
            for meal in MealLibrary.shared.items { map[meal.id] = meal }
            for meal in remote {
                if let local = map[meal.id] {
                    if (meal.modified ?? meal.created) > (local.modified ?? local.created) { map[meal.id] = meal }
                } else {
                    map[meal.id] = meal
                }
            }
            MealLibrary.shared.applySynced(map.values.filter { tomb["library:" + $0.id.uuidString] == nil })
        }

        lastSync = Date()
        if !status.hasPrefix("Settings updated") && !status.hasPrefix("Synced, but") { status = "Up to date" }
    }
}

struct CloudSyncSettingsView: View {
    @State private var enabled = CloudSync.shared.enabled
    private var sync = CloudSync.shared

    var body: some View {
        Form {
            Section {
                Toggle("Sync with iCloud", isOn: $enabled)
                    .onChange(of: enabled) { _, on in CloudSync.shared.setEnabled(on) }
            } footer: {
                Text("Backs up your appearance and layout preferences and keeps them the same on your devices signed in to the same Apple Account. It uses your own iCloud, not a CGMate server. Health information is never stored in iCloud.")
            }

            if enabled {
                Section("Status") {
                    LabeledContent("Status", value: sync.status)
                    if let last = sync.lastSync {
                        LabeledContent("Last sync", value: last.formatted(date: .abbreviated, time: .shortened))
                    }
                    Button("Sync Now") { CloudSync.shared.start() }
                }
            }

            Section("Syncs") {
                Label("Appearance: colors, text size, theme", systemImage: "paintpalette")
                Label("Layout: which cards and stats you show", systemImage: "slider.horizontal.3")
            }

            Section("Stays on each device") {
                Label("Meal journal, meal library, photos, profile and glucose targets", systemImage: "heart.text.square")
                Label("Glucose and treatments come from Nightscout or Tidepool", systemImage: "drop")
                Label("API keys, secrets and passwords. Enter them on each device", systemImage: "key")
                Label("Chat history, AI consent and the app lock", systemImage: "lock")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("iCloud Sync")
    }
}
