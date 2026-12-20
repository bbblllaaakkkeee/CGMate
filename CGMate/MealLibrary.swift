//
//  MealLibrary.swift
//  CGMate
//
//  Favorite meals, custom foods and recipes, plus glycemic index and meal scores.
//

import SwiftUI

struct RecipeIngredient: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String = ""
    var carbs: Double = 0
    var protein: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
}

struct SavedMeal: Identifiable, Codable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case meal = "Favorites"
        case food = "Foods"
        case recipe = "Recipes"

        var id: String { rawValue }

        var singular: String {
            switch self {
            case .meal: return "Favorite meal"
            case .food: return "Food"
            case .recipe: return "Recipe"
            }
        }

        var icon: String {
            switch self {
            case .meal: return "star.fill"
            case .food: return "carrot.fill"
            case .recipe: return "frying.pan.fill"
            }
        }
    }

    var id = UUID()
    var name: String
    var kind: Kind
    var servingLabel: String = "1 serving"
    var carbs: Double = 0
    var protein: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var ingredients: [RecipeIngredient] = []
    var servingsPerRecipe: Double = 1
    var useCount: Int = 0
    var lastUsed: Date? = nil
    var created = Date()
    var photoFile: String? = nil
    var modified: Date? = nil

    var netCarbs: Double { max(0, carbs - fiber) }
}

@Observable
@MainActor
final class MealLibrary {
    static let shared = MealLibrary()
    private let key = "savedMeals"
    var items: [SavedMeal] = []

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([SavedMeal].self, from: data) {
            items = saved
        }
    }

    private func save() {
        CloudSync.shared.schedulePush()
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func applySynced(_ merged: [SavedMeal]) {
        items = merged
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: key) }
    }

    func upsert(_ incoming: SavedMeal) {
        var meal = incoming
        meal.modified = Date()
        if let index = items.firstIndex(where: { $0.id == meal.id }) {
            items[index] = meal
        } else {
            items.append(meal)
        }
        save()
    }

    func delete(_ id: UUID) {
        CloudSync.shared.recordDeletion(kind: "library", id: id)
        items.removeAll { $0.id == id }
        save()
    }

    func markUsed(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].useCount += 1
        items[index].lastUsed = Date()
        save()
    }

    func sorted(_ kind: SavedMeal.Kind, search: String) -> [SavedMeal] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items
            .filter { $0.kind == kind && (term.isEmpty || $0.name.lowercased().contains(term)) }
            .sorted {
                switch ($0.lastUsed, $1.lastUsed) {
                case let (a?, b?): return a > b
                case (_?, nil): return true
                case (nil, _?): return false
                default: return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                }
            }
    }

    // Called from the chat meal card.
    func saveFavorite(from mealItems: [MealItem]) {
        let name = String(mealItems.map(\.foodName).joined(separator: ", ").prefix(60))
        guard !name.isEmpty else { return }
        if items.contains(where: { $0.kind == .meal && $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return }
        upsert(SavedMeal(
            name: name,
            kind: .meal,
            servingLabel: "1 meal",
            carbs: mealItems.reduce(0) { $0 + $1.carbs },
            protein: mealItems.reduce(0) { $0 + $1.protein },
            fat: mealItems.reduce(0) { $0 + $1.fat },
            fiber: mealItems.reduce(0) { $0 + $1.fiber }
        ))
    }

    // How your glucose usually responds to each saved meal, matched by the name it was logged under.
    func scores(entries: [GlucoseEntry], treatments: [Treatment]) -> [UUID: MealScore] {
        var result: [UUID: MealScore] = [:]
        for meal in items {
            let matching = treatments.filter {
                ($0.notes ?? "").caseInsensitiveCompare(meal.name) == .orderedSame
            }
            guard !matching.isEmpty else { continue }
            let impacts = MealImpact.compute(entries: entries, treatments: matching)
            guard !impacts.isEmpty else { continue }
            let count = impacts.count
            result[meal.id] = MealScore(
                count: count,
                averageRise: impacts.map(\.rise).reduce(0, +) / count,
                averagePeakMinutes: impacts.map(\.minutesToPeak).reduce(0, +) / count,
                inRangePercent: impacts.filter(\.stayedInRange).count * 100 / count
            )
        }
        return result
    }
}

struct MealScore {
    let count: Int
    let averageRise: Int
    let averagePeakMinutes: Int
    let inRangePercent: Int

    var summary: String {
        "Usually \(GlucoseUnit.signed(averageRise)) \(GlucoseUnit.label), peaks ~\(averagePeakMinutes) min (\(count)x)"
    }
}

// Approximate glycemic index values for common foods (published tables vary by preparation).
enum GlycemicIndex {
    private static let table: [(String, Int)] = [
        ("white bread", 75), ("whole wheat bread", 74), ("sourdough", 54), ("bagel", 72), ("bread", 73),
        ("white rice", 73), ("brown rice", 68), ("basmati", 58), ("rice", 73), ("pasta", 49), ("spaghetti", 49),
        ("noodle", 55), ("couscous", 65), ("quinoa", 53), ("oatmeal", 55), ("porridge", 55), ("oats", 55),
        ("corn flakes", 81), ("cornflakes", 81), ("cereal", 70), ("granola", 55), ("pancake", 67), ("waffle", 76),
        ("croissant", 67), ("donut", 76), ("doughnut", 76), ("cookie", 55), ("cake", 60), ("muffin", 60),
        ("tortilla", 52), ("pizza", 60), ("pretzel", 83), ("rice cake", 82), ("popcorn", 65), ("chips", 56),
        ("french fries", 63), ("fries", 63), ("sweet potato", 63), ("potato", 78), ("carrot", 47), ("corn", 52),
        ("banana", 51), ("apple", 36), ("orange juice", 50), ("orange", 43), ("grape", 59), ("watermelon", 76),
        ("strawberr", 40), ("mango", 51), ("pineapple", 59), ("pear", 38), ("peach", 42), ("raisin", 64),
        ("milk", 39), ("yogurt", 41), ("ice cream", 51), ("chocolate", 40), ("candy", 78), ("jelly bean", 78),
        ("sugar", 65), ("honey", 61), ("cola", 63), ("soda", 63), ("apple juice", 41), ("lentil", 32),
        ("chickpea", 28), ("kidney bean", 24), ("black bean", 30), ("beans", 30), ("hummus", 6)
    ]

    static func lookup(_ name: String) -> Int? {
        let lowered = name.lowercased()
        return table
            .sorted { $0.0.count > $1.0.count }
            .first { lowered.contains($0.0) }?.1
    }

    static func load(gi: Int, carbs: Double) -> Double {
        Double(gi) * carbs / 100
    }

    static func giLabel(_ gi: Int) -> String {
        gi <= 55 ? "low" : (gi <= 69 ? "medium" : "high")
    }

    static func glLabel(_ load: Double) -> String {
        load <= 10 ? "low" : (load < 20 ? "medium" : "high")
    }
}
