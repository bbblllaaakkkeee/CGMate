//
//  HealthSync.swift
//  CGMate
//
//  Reads workouts, weight and steps from Apple Health (read-only).
//  Needs the HealthKit capability on the CGMate target in Xcode.
//

import SwiftUI
import HealthKit

struct WeightEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var date: Date
    var kg: Double
    var sourceID: String? = nil
}

struct A1CEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var date: Date
    var value: Double
}

@Observable
@MainActor
final class BodyStore {
    static let shared = BodyStore()
    private let weightKey = "bodyWeights"
    private let a1cKey = "bodyA1C"
    var weights: [WeightEntry] = []
    var a1cs: [A1CEntry] = []

    init() {
        if let data = UserDefaults.standard.data(forKey: weightKey),
           let saved = try? JSONDecoder().decode([WeightEntry].self, from: data) { weights = saved }
        if let data = UserDefaults.standard.data(forKey: a1cKey),
           let saved = try? JSONDecoder().decode([A1CEntry].self, from: data) { a1cs = saved }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(weights) { UserDefaults.standard.set(data, forKey: weightKey) }
        if let data = try? JSONEncoder().encode(a1cs) { UserDefaults.standard.set(data, forKey: a1cKey) }
    }

    func addWeight(_ entry: WeightEntry) {
        weights.append(entry)
        weights.sort { $0.date > $1.date }
        save()
    }

    func deleteWeight(_ id: UUID) {
        weights.removeAll { $0.id == id }
        save()
    }

    func addA1C(_ entry: A1CEntry) {
        a1cs.append(entry)
        a1cs.sort { $0.date > $1.date }
        save()
    }

    func deleteA1C(_ id: UUID) {
        a1cs.removeAll { $0.id == id }
        save()
    }
}

extension TherapyStore {
    static func saveEvents(_ events: [HealthEvent]) {
        if let data = try? JSONEncoder().encode(events) {
            UserDefaults.standard.set(data, forKey: eventsKey)
        }
    }
}

@Observable
@MainActor
final class HealthSync {
    static let shared = HealthSync()
    private let store = HKHealthStore()
    var status = "Not connected"
    var stepsToday: Int?
    var lastSync: Date?

    static var enabled: Bool { UserDefaults.standard.bool(forKey: "healthSyncEnabled") }

    private var importWorkouts: Bool { UserDefaults.standard.object(forKey: "healthImportWorkouts") as? Bool ?? true }
    private var importWeight: Bool { UserDefaults.standard.object(forKey: "healthImportWeight") as? Bool ?? true }

    func connect() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "Health data isn't available on this device."
            return
        }
        let types: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.bodyMass),
            HKQuantityType(.stepCount)
        ]
        do {
            try await store.requestAuthorization(toShare: [], read: types)
            UserDefaults.standard.set(true, forKey: "healthSyncEnabled")
            status = "Connected"
            await sync()
        } catch {
            status = "Couldn't connect. In Xcode, select the CGMate target, open Signing & Capabilities, and add HealthKit. \(error.localizedDescription)"
        }
    }

    func disconnect() {
        UserDefaults.standard.set(false, forKey: "healthSyncEnabled")
        status = "Not connected"
        stepsToday = nil
    }

    func sync() async {
        guard Self.enabled, HKHealthStore.isHealthDataAvailable() else { return }
        do {
            if importWorkouts { try await syncWorkouts() }
            if importWeight { try await syncWeight() }
            try await loadSteps()
            lastSync = Date()
            status = "Connected"
        } catch {
            status = "Sync failed: \(error.localizedDescription)"
        }
    }

    private func workoutName(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: return "Run"
        case .walking: return "Walk"
        case .cycling: return "Ride"
        case .swimming: return "Swim"
        case .hiking: return "Hike"
        case .yoga: return "Yoga"
        case .highIntensityIntervalTraining: return "HIIT"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Strength"
        case .elliptical: return "Elliptical"
        case .rowing: return "Row"
        default: return "Workout"
        }
    }

    private func syncWorkouts() async throws {
        let start = Date().addingTimeInterval(-14 * 86_400)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 50
        )
        let workouts = try await descriptor.result(for: store)
        var events = TherapyStore.loadEvents()
        var changed = false
        for workout in workouts {
            let source = workout.uuid.uuidString
            guard !events.contains(where: { $0.sourceID == source }) else { continue }
            let minutes = Int((workout.duration / 60).rounded())
            guard minutes >= 10 else { continue }
            events.append(HealthEvent(date: workout.startDate, kind: "Exercise", note: "\(workoutName(workout.workoutActivityType)), \(minutes) min", sourceID: source))
            changed = true
        }
        if changed {
            events.sort { $0.date > $1.date }
            TherapyStore.saveEvents(events)
        }
    }

    private func syncWeight() async throws {
        let type = HKQuantityType(.bodyMass)
        let start = Date().addingTimeInterval(-180 * 86_400)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 90
        )
        let samples = try await descriptor.result(for: store)
        let body = BodyStore.shared
        for sample in samples {
            let source = sample.uuid.uuidString
            guard !body.weights.contains(where: { $0.sourceID == source }) else { continue }
            let kg = sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
            body.addWeight(WeightEntry(date: sample.startDate, kg: kg, sourceID: source))
        }
    }

    private func loadSteps() async throws {
        let type = HKQuantityType(.stepCount)
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date())
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: predicate),
            options: .cumulativeSum
        )
        let statistics = try await descriptor.result(for: store)
        stepsToday = statistics?.sumQuantity().map { Int($0.doubleValue(for: .count())) }
    }
}
