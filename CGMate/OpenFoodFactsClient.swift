//
//  OpenFoodFactsClient.swift
//  CGMate
//
//  Created by Blake K on 8/3/26.
//


import Foundation

class OpenFoodFactsClient {
    // Open Food Facts is free, keyless, and covers most packaged/branded foods by barcode [web:301].
    func lookupProduct(barcode: String) async throws -> MealItem? {
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json") else {
            throw URLError(.badURL)
        }
        
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        
        let decoded = try JSONDecoder().decode(OpenFoodFactsResponse.self, from: data)
        guard decoded.status == 1, let product = decoded.product else { return nil }
        
        let name = product.productName ?? "Scanned item"
        let servingGrams = parseServingGrams(product.servingSize) ?? 100
        let scale = servingGrams / 100.0
        
        let nutriments = product.nutriments
        return MealItem(
            foodName: name,
            portionGrams: servingGrams,
            carbs: (nutriments?.carbohydrates100g ?? 0) * scale,
            protein: (nutriments?.proteins100g ?? 0) * scale,
            fat: (nutriments?.fat100g ?? 0) * scale,
            fiber: (nutriments?.fiber100g ?? 0) * scale
        )
    }
    
    // Serving size comes back as free text like "30 g" or "1 bar (45g)"; extract the first number.
    private func parseServingGrams(_ text: String?) -> Double? {
        guard let text = text else { return nil }
        let digitsAndDot = text.filter { $0.isNumber || $0 == "." }
        return Double(digitsAndDot)
    }
}

struct OpenFoodFactsResponse: Decodable {
    let status: Int?
    let product: OpenFoodFactsProduct?
}

struct OpenFoodFactsProduct: Decodable {
    let productName: String?
    let servingSize: String?
    let nutriments: OpenFoodFactsNutriments?
    
    enum CodingKeys: String, CodingKey {
        case productName = "product_name"
        case servingSize = "serving_size"
        case nutriments
    }
}

struct OpenFoodFactsNutriments: Decodable {
    let carbohydrates100g: Double?
    let proteins100g: Double?
    let fat100g: Double?
    let fiber100g: Double?
    
    enum CodingKeys: String, CodingKey {
        case carbohydrates100g = "carbohydrates_100g"
        case proteins100g = "proteins_100g"
        case fat100g = "fat_100g"
        case fiber100g = "fiber_100g"
    }
}
