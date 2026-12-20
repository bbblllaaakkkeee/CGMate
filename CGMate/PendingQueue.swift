//
//  PendingQueue.swift
//  CGMate
//
//  Meals logged without a connection wait here and upload automatically later.
//

import SwiftUI

struct PendingMeal: Identifiable, Codable {
    var id = UUID()
    var date: Date
    var name: String
    var carbs: Double
    var protein: Double
    var fat: Double
    var fiber: Double
    var insulin: Double?
    var attempts = 0
}

@Observable
final class PendingQueue {
    static let shared = PendingQueue()
    private let key = "pendingMealLogs"
    private(set) var items: [PendingMeal] = []

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([PendingMeal].self, from: data) {
            items = saved
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func add(_ meal: PendingMeal) {
        items.append(meal)
        persist()
    }

    static func isConnectivity(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost,
             .cannotFindHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
            return true
        default:
            return false
        }
    }

    // Sends waiting meals in order. Stops at the first connection problem.
    func flush(_ client: NightscoutClient) async {
        for meal in items {
            do {
                try await client.logTreatment(
                    carbs: meal.carbs > 0 ? meal.carbs : nil,
                    insulin: (meal.insulin ?? 0) > 0 ? meal.insulin : nil,
                    notes: meal.name,
                    protein: meal.protein > 0 ? meal.protein : nil,
                    fat: meal.fat > 0 ? meal.fat : nil,
                    fiber: meal.fiber > 0 ? meal.fiber : nil,
                    date: meal.date
                )
                items.removeAll { $0.id == meal.id }
            } catch {
                if PendingQueue.isConnectivity(error) { break }
                if let index = items.firstIndex(where: { $0.id == meal.id }) {
                    items[index].attempts += 1
                    if items[index].attempts >= 5 { items.remove(at: index) }
                }
            }
        }
        persist()
    }
}

struct PendingUploadsNote: View {
    private var queue = PendingQueue.shared

    var body: some View {
        if queue.items.count > 0 {
            Label("\(queue.items.count) meal\(queue.items.count == 1 ? "" : "s") saved offline. They upload when you are back online.", systemImage: "icloud.slash")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }
}

extension AppModel {
    func flushPendingLogs() async {
        guard !DemoMode.enabled, !PendingQueue.shared.items.isEmpty else { return }
        let client = NightscoutClient(baseURL: nightscoutURL, apiSecret: nightscoutSecret)
        await PendingQueue.shared.flush(client)
    }
}
