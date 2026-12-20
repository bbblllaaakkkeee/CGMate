//
//  USDAClient.swift
//  CGMate
//
//  Created by Blake K on 8/2/26.
//


import Foundation

class USDAClient {
    let apiKey: String
    
    init(apiKey: String) {
        self.apiKey = apiKey.isEmpty ? "DEMO_KEY" : apiKey
    }
    
    // Looks up a food by name, returns per-portion carbs/protein/fat/fiber scaled to the given gram amount.
    // USDA nutrient values are per 100g, so we scale manually [web:116].
    func lookupNutrition(foodName: String, portionGrams: Double) async throws -> USDANutrition? {
        var components = URLComponents(string: "https://api.nal.usda.gov/fdc/v1/foods/search")
        components?.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "query", value: foodName),
            URLQueryItem(name: "pageSize", value: "1"),
            URLQueryItem(name: "dataType", value: "Foundation,SR Legacy")
        ]
        
        guard let url = components?.url else {
            throw URLError(.badURL)
        }
        
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        
        let decoded = try JSONDecoder().decode(USDASearchResponse.self, from: data)
        guard let food = decoded.foods?.first else { return nil }
        
        // USDA nutrient numbers: 205 = carbs, 203 = protein, 204 = fat, 291 = fiber, all per 100g [web:116]
        var carbsPer100g: Double = 0
        var proteinPer100g: Double = 0
        var fatPer100g: Double = 0
        var fiberPer100g: Double = 0
        
        for nutrient in food.foodNutrients ?? [] {
            switch nutrient.nutrientNumber {
            case "205": carbsPer100g = nutrient.value ?? 0
            case "203": proteinPer100g = nutrient.value ?? 0
            case "204": fatPer100g = nutrient.value ?? 0
            case "291": fiberPer100g = nutrient.value ?? 0
            default: break
            }
        }
        
        let scale = portionGrams / 100.0
        return USDANutrition(
            foodDescription: food.description ?? foodName,
            carbs: carbsPer100g * scale,
            protein: proteinPer100g * scale,
            fat: fatPer100g * scale,
            fiber: fiberPer100g * scale
        )
    }
}

struct USDANutrition {
    let foodDescription: String
    let carbs: Double
    let protein: Double
    let fat: Double
    let fiber: Double
}

struct USDASearchResponse: Decodable {
    let foods: [USDAFood]?
}

struct USDAFood: Decodable {
    let description: String?
    let foodNutrients: [USDANutrient]?
}

struct USDANutrient: Decodable {
    let nutrientNumber: String?
    let value: Double?
}
