//
//  CGMatePlusFeatures.swift
//  CGMate
//
//  Modular, toggleable features: Pre-Bolus Countdown, Hypo Rescue Card,
//  Site & Sensor Tracker, 1-Tap Activity Chips, 2-Hour Meal Check-In,
//  Nearby Restaurant Recall, and Weekly Endo Snapshot Card.
//

import CoreLocation
@preconcurrency import MapKit
import SwiftUI

enum CGMatePlusKeys {
    static let preBolusCountdown = "plusPreBolusCountdown"
    static let preBolusMinutes = "plusPreBolusMinutes"
    static let mealCheckIn = "plusMealCheckIn"
    static let nearbyPlaces = "plusNearbyPlaces"
    static let hypoCard = "plusHypoCard"
    static let siteSensorTracker = "plusSiteSensorTracker"
    static let exerciseChips = "plusExerciseChips"
    static let weeklySnapshot = "plusWeeklySnapshot"
}

// MARK: - 1. Pre-Bolus Countdown Store & Banner

@Observable
@MainActor
final class PreBolusTimerStore {
    static let shared = PreBolusTimerStore()

    var mealName: String?
    var targetDate: Date?

    private init() {}

    var isActive: Bool {
        guard let targetDate else { return false }
        return targetDate > Date()
    }

    func startIfEnabled(mealName: String = "Meal") {
        let defaults = UserDefaults.standard
        let enabled = defaults.object(forKey: CGMatePlusKeys.preBolusCountdown) == nil
            ? true
            : defaults.bool(forKey: CGMatePlusKeys.preBolusCountdown)
        guard enabled else { return }

        let storedMinutes = defaults.integer(forKey: CGMatePlusKeys.preBolusMinutes)
        let minutes = storedMinutes > 0 ? storedMinutes : 15

        self.mealName = mealName
        self.targetDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        Task {
            _ = await PreBolus.start(minutes: minutes, meal: mealName)
        }
    }

    func cancel() {
        mealName = nil
        targetDate = nil
        PreBolus.cancel()
    }
}

struct PreBolusCountdownCard: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(CGMatePlusKeys.preBolusCountdown) private var enabled = true
    private let timerStore = PreBolusTimerStore.shared

    var body: some View {
        if enabled, timerStore.isActive, let target = timerStore.targetDate {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = max(0, Int(target.timeIntervalSince(context.date)))
                let mins = remaining / 60
                let secs = remaining % 60
                HStack(spacing: 12) {
                    Image(systemName: "timer")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(appModel.selectedTheme.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pre-Bolus: \(timerStore.mealName ?? "Meal")")
                            .font(.subheadline.weight(.semibold))
                        Text("Eat at \(target.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(String(format: "%d:%02d", mins, secs))
                        .font(.title3.monospacedDigit().bold())
                        .foregroundStyle(appModel.selectedTheme.color)
                    Button {
                        timerStore.cancel()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .glassEffect(.regular.tint(appModel.selectedTheme.color.opacity(0.25)), in: .rect(cornerRadius: 16))
            }
        }
    }
}

// MARK: - 2. Hypo / Rescue Carb Card

struct HypoRescueCard: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(CGMatePlusKeys.hypoCard) private var enabled = true
    @State private var loggedMessage: String?

    private var shouldShow: Bool {
        guard enabled, let latest = appModel.stats.latest else { return false }
        let ageMin = Date().timeIntervalSince(latest.date) / 60
        guard ageMin < 25 else { return false }
        return latest.sgv < GlucoseThresholds.low
    }

    var body: some View {
        if shouldShow, let latest = appModel.stats.latest {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Low Glucose (\(GlucoseUnit.string(latest.sgv)) \(appModel.glucoseTrend))", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.red)
                    Spacer()
                    Text("Suggest ~15 g")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                if let loggedMessage {
                    Text(loggedMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 8) {
                        Button {
                            logRescue(grams: 15)
                        } label: {
                            Text("Log 15g + 15m Timer")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)

                        Button {
                            logRescue(grams: 8)
                        } label: {
                            Text("Log 8g")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding(14)
            .glassEffect(.regular.tint(Color.red.opacity(0.25)), in: .rect(cornerRadius: 16))
        }
    }

    private func logRescue(grams: Double) {
        Task {
            try? await appModel.logMeal(name: "Rescue Carbs", carbs: grams, protein: 0, fat: 0, insulin: nil, addToJournal: false)
            _ = await PreBolus.start(minutes: 15, meal: "Low BG Re-check")
            loggedMessage = "Logged \(Int(grams)) g fast carbs — re-check reminder set for 15 min."
        }
    }
}

// MARK: - 3. Pod / Site & CGM Sensor Tracker

struct SiteSensorTrackerCard: View {
    @AppStorage(CGMatePlusKeys.siteSensorTracker) private var enabled = true
    @AppStorage("plusPodChangedAt") private var podChangedTimestamp: Double = 0
    @AppStorage("plusSensorChangedAt") private var sensorChangedTimestamp: Double = 0
    @State private var confirmTarget: TrackerTarget?

    enum TrackerTarget: String, Identifiable {
        case pod = "Pump Site / Pod"
        case sensor = "CGM Sensor"
        var id: String { rawValue }
    }

    var body: some View {
        if enabled {
            HStack(spacing: 10) {
                trackerPill(
                    title: "Pump Site",
                    timestamp: podChangedTimestamp,
                    warnHours: 72,
                    icon: "syringe.fill"
                ) {
                    confirmTarget = .pod
                }

                trackerPill(
                    title: "CGM Sensor",
                    timestamp: sensorChangedTimestamp,
                    warnHours: 240,
                    icon: "sensor.tag.radiowaves.forward.fill"
                ) {
                    confirmTarget = .sensor
                }
            }
            .confirmationDialog(
                "Reset \(confirmTarget?.rawValue ?? "") Timer?",
                isPresented: Binding(get: { confirmTarget != nil }, set: { if !$0 { confirmTarget = nil } }),
                titleVisibility: .visible
            ) {
                Button("Mark Changed Now") {
                    let now = Date().timeIntervalSince1970
                    if confirmTarget == .pod {
                        podChangedTimestamp = now
                        var events = TherapyStore.loadEvents()
                        events.insert(HealthEvent(date: Date(), kind: "Site change", note: "Logged from Home"), at: 0)
                        TherapyStore.saveEvents(events)
                    } else if confirmTarget == .sensor {
                        sensorChangedTimestamp = now
                    }
                    confirmTarget = nil
                }
                Button("Cancel", role: .cancel) { confirmTarget = nil }
            }
        }
    }

    private func trackerPill(title: String, timestamp: Double, warnHours: Double, icon: String, action: @escaping () -> Void) -> some View {
        let ageText: String
        let isDue: Bool
        if timestamp <= 0 {
            ageText = "Tap to set"
            isDue = false
        } else {
            let hours = max(0, Date().timeIntervalSince1970 - timestamp) / 3600
            let days = Int(hours / 24)
            let remHours = Int(hours) % 24
            ageText = days > 0 ? "\(days)d \(remHours)h" : "\(remHours)h"
            isDue = hours >= warnHours
        }

        return Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(isDue ? Color.orange : Color.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(ageText)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(isDue ? Color.orange : Color.primary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 4. 1-Tap Exercise & Activity Chips

struct QuickActivityChipsRow: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(CGMatePlusKeys.exerciseChips) private var enabled = true
    @State private var lastTagged: String?

    private let activities: [(label: String, kind: String, icon: String)] = [
        ("Walk 30m", "Exercise", "figure.walk"),
        ("Run", "Exercise", "figure.run"),
        ("Weights", "Exercise", "dumbbell.fill"),
        ("Stress", "Stress", "brain.head.profile")
    ]

    var body: some View {
        if enabled {
            VStack(alignment: .leading, spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(activities, id: \.label) { item in
                            Button {
                                var events = TherapyStore.loadEvents()
                                events.insert(HealthEvent(date: Date(), kind: item.kind, note: item.label), at: 0)
                                TherapyStore.saveEvents(events)
                                lastTagged = item.label
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                                    if lastTagged == item.label { lastTagged = nil }
                                }
                            } label: {
                                Label(item.label, systemImage: item.icon)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(
                                lastTagged == item.label
                                    ? .regular.tint(appModel.selectedTheme.color).interactive()
                                    : .regular.interactive(),
                                in: .capsule
                            )
                        }
                    }
                }
                if let lastTagged {
                    Text("Tagged \"\(lastTagged)\" for Coach")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - 5. 2-Hour Meal Check-In Card

struct MealCheckInCard: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(CGMatePlusKeys.mealCheckIn) private var enabled = true
    @AppStorage("plusDismissedMealDate") private var dismissedTimestamp: Double = 0
    @State private var feedbackLabel: String?

    private var candidateMeal: (treatment: Treatment, impact: MealImpact)? {
        guard enabled else { return nil }
        let now = Date()
        let recent = appModel.recentTreatments.first { t in
            let ageMin = now.timeIntervalSince(t.date) / 60
            return (t.carbs ?? 0) >= 10 && ageMin >= 90 && ageMin <= 240 && abs(t.date.timeIntervalSince1970 - dismissedTimestamp) > 60
        }
        guard let meal = recent else { return nil }
        let impacts = MealImpact.compute(entries: appModel.recentEntries, treatments: [meal])
        guard let impact = impacts.first else { return nil }
        return (meal, impact)
    }

    var body: some View {
        if let candidate = candidateMeal {
            let carbs = Int((candidate.treatment.carbs ?? 0).rounded())
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("2-Hr Meal Check-In", systemImage: "fork.knife.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(appModel.selectedTheme.color)
                    Spacer()
                    Text("+\(candidate.impact.rise) \(GlucoseUnit.label) peak")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(candidate.impact.rise > 60 ? .orange : .green)
                }
                Text("\(candidate.treatment.notes ?? "Meal") (\(carbs) g carbs) — peaked at \(GlucoseUnit.string(candidate.impact.peak)).")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let feedbackLabel {
                    Text("Saved: \(feedbackLabel)")
                        .font(.caption2)
                        .foregroundStyle(.green)
                } else {
                    HStack(spacing: 8) {
                        Button("Nailed It") {
                            feedbackLabel = "Nailed It"
                            dismissedTimestamp = candidate.treatment.date.timeIntervalSince1970
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)

                        Button("More Pre-Bolus") {
                            feedbackLabel = "Try longer pre-bolus next time"
                            dismissedTimestamp = candidate.treatment.date.timeIntervalSince1970
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)

                        Spacer()
                        Button("Dismiss") {
                            dismissedTimestamp = candidate.treatment.date.timeIntervalSince1970
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(14)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
    }
}

// MARK: - 6. Nearby Restaurant Recall (MapKit + Local Save)

struct CGMateNearbyPlace: Identifiable, Hashable {
    let id: String
    let name: String
    let latitude: Double
    let longitude: Double
    let distanceMeters: Double

    var distanceLabel: String {
        let feet = distanceMeters * 3.28084
        return feet < 1000 ? "\(Int(feet.rounded())) ft" : String(format: "%.1f mi", distanceMeters / 1609.34)
    }
}

struct SavedPlaceMeal: Identifiable, Codable, Hashable {
    var id = UUID()
    let placeName: String
    let latitude: Double
    let longitude: Double
    let mealName: String
    let carbs: Double
    let fat: Double
    let protein: Double
}

@Observable
@MainActor
final class NearbyPlacesManager: NSObject {
    static let shared = NearbyPlacesManager()

    var places: [CGMateNearbyPlace] = []
    var isScanning = false
    var savedMeals: [SavedPlaceMeal] = []

    private let locationManager = CLLocationManager()
    private var pendingScan = false
    private let fileURL: URL

    override init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = support.appendingPathComponent("CGMatePlaceMeals.json")
        super.init()
        locationManager.delegate = self
        loadSavedMeals()
    }

    func scanNearby() {
        let enabled = UserDefaults.standard.object(forKey: CGMatePlusKeys.nearbyPlaces) == nil
            ? true
            : UserDefaults.standard.bool(forKey: CGMatePlusKeys.nearbyPlaces)
        guard enabled else { return }

        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            pendingScan = true
            locationManager.requestWhenInUseAuthorization()
        } else if status == .authorizedWhenInUse || status == .authorizedAlways {
            isScanning = true
            locationManager.requestLocation()
        }
    }

    func meals(at place: CGMateNearbyPlace) -> [SavedPlaceMeal] {
        let targetLoc = CLLocation(latitude: place.latitude, longitude: place.longitude)
        let targetName = place.name.lowercased()
        return savedMeals.filter {
            $0.placeName.lowercased() == targetName ||
                targetLoc.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) <= 180
        }
    }

    func saveMeal(name: String, carbs: Double, fat: Double = 0, protein: Double = 0, at place: CGMateNearbyPlace) {
        let entry = SavedPlaceMeal(
            placeName: place.name,
            latitude: place.latitude,
            longitude: place.longitude,
            mealName: name,
            carbs: carbs,
            fat: fat,
            protein: protein
        )
        savedMeals.insert(entry, at: 0)
        if let data = try? JSONEncoder().encode(savedMeals) {
            try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func loadSavedMeals() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([SavedPlaceMeal].self, from: data)
        else { return }
        savedMeals = decoded
    }

    private func queryMapKit(near location: CLLocation) async {
        let req = MKLocalPointsOfInterestRequest(center: location.coordinate, radius: 300)
        req.pointOfInterestFilter = MKPointOfInterestFilter(including: [.restaurant, .cafe, .bakery, .brewery, .foodMarket])
        if let response = try? await MKLocalSearch(request: req).start() {
            var seen = Set<String>()
            places = response.mapItems.compactMap { item in
                guard let name = item.name, !name.isEmpty else { return nil }
                let loc = item.placemark.location ?? CLLocation(latitude: item.placemark.coordinate.latitude, longitude: item.placemark.coordinate.longitude)
                return CGMateNearbyPlace(
                    id: "\(name.lowercased())_\(Int(loc.coordinate.latitude * 10000))",
                    name: name,
                    latitude: loc.coordinate.latitude,
                    longitude: loc.coordinate.longitude,
                    distanceMeters: location.distance(from: loc)
                )
            }
            .sorted { $0.distanceMeters < $1.distanceMeters }
            .filter { seen.insert($0.name.lowercased()).inserted }
            .prefix(6)
            .map { $0 }
        }
        isScanning = false
    }
}

extension NearbyPlacesManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if pendingScan && (status == .authorizedWhenInUse || status == .authorizedAlways) {
                pendingScan = false
                isScanning = true
                locationManager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            await queryMapKit(near: loc)
        }
    }

    nonisolated func locationManager(_: CLLocationManager, didFailWithError _: Error) {
        Task { @MainActor in isScanning = false }
    }
}

// MARK: - 7. Weekly Endo Snapshot Card

struct WeeklyEndoSnapshotCard: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(CGMatePlusKeys.weeklySnapshot) private var enabled = true

    private var sevenDayStats: GlucoseStats {
        let now = Date()
        let start = now.addingTimeInterval(-7 * 86_400)
        return GlucoseStats.compute(
            entries: appModel.recentEntries,
            treatments: appModel.recentTreatments,
            rangeDays: 7,
            windowStart: start,
            windowEnd: now
        )
    }

    var body: some View {
        if enabled {
            let s = sevenDayStats
            let lows = LowEpisodes.count(in: s.rangeEntries)
            let summaryText = "CGMate 7-Day Snapshot: \(s.timeInRange)% TIR, Avg \(GlucoseUnit.string(s.average)) \(GlucoseUnit.label), GMI \(String(format: "%.1f%%", s.gmi)), \(lows) lows."

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("7-Day Endo Snapshot", systemImage: "doc.text.image")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    ShareLink(item: summaryText) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.caption.weight(.semibold))
                    }
                }

                HStack {
                    snapshotMetric("7d TIR", "\(s.timeInRange)%", color: .green)
                    Spacer()
                    snapshotMetric("Avg BG", GlucoseUnit.string(s.average), color: .primary)
                    Spacer()
                    snapshotMetric("GMI", String(format: "%.1f%%", s.gmi), color: .primary)
                    Spacer()
                    snapshotMetric("Lows", "\(lows)", color: lows > 0 ? .red : .green)
                }
            }
            .padding(14)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
    }

    private func snapshotMetric(_ label: String, _ value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
