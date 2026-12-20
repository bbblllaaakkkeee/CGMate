//
//  MealPhotoAnalysis.swift
//  CGMate
//
//  Created by Blake K on 8/2/26.
//


import Foundation

struct MealItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var foodName: String
    var portionGrams: Double
    var carbs: Double
    var protein: Double
    var fat: Double
    var fiber: Double
}

private struct MealItemDTO: Decodable {
    let foodName: String
    let portionGrams: Double
    let carbs: Double
    let protein: Double
    let fat: Double
    let fiber: Double
}

private struct MealPhotoAnalysisResponse: Decodable {
    let items: [MealItemDTO]
}

struct MealPhotoAnalysis {
    // Vision models sometimes wrap JSON in markdown code fences; this strips that before decoding.
    static func parse(from rawText: String) -> [MealItem]? {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            cleaned = cleaned.replacingOccurrences(of: "```json", with: "")
            cleaned = cleaned.replacingOccurrences(of: "```", with: "")
            cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let data = cleaned.data(using: .utf8) else { return nil }
        guard let decoded = try? JSONDecoder().decode(MealPhotoAnalysisResponse.self, from: data) else {
            return nil
        }
        return decoded.items.map {
            MealItem(foodName: $0.foodName, portionGrams: $0.portionGrams, carbs: $0.carbs, protein: $0.protein, fat: $0.fat, fiber: $0.fiber)
        }
    }
}
