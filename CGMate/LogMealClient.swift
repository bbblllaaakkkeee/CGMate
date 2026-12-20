//
//  LogMealFile.swift
//  CGMate
//
//  Created by Blake K on 8/2/26.
//


import Foundation

class LogMealClient {
    let token: String
    
    init(token: String) {
        self.token = token
    }
    
    // Step 1: upload photo, get back an imageId and the top recognized dish name
    private func recognizeImage(imageData: Data) async throws -> (imageId: String, foodName: String) {
        guard let url = URL(string: "https://api.logmeal.es/v2/image/segmentation/complete") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        let boundary = UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"image\"; filename=\"meal.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(imageData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "no response body"
            throw NSError(domain: "LogMeal", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: "LogMeal recognition error: \(bodyText)"])
        }
        
        let decoded = try JSONDecoder().decode(LogMealRecognitionResponse.self, from: data)
        guard let imageId = decoded.imageId else {
            throw NSError(domain: "LogMeal", code: -2, userInfo: [NSLocalizedDescriptionKey: "LogMeal didn't return an image ID."])
        }
        let topName = decoded.segmentationResults?.first?.recognitionResults?.first?.name ?? "Unknown food"
        return (String(imageId), topName)
    }
    
    // Step 2: request nutritional info for the recognized image
    private func fetchNutrition(imageId: String) async throws -> (carbs: Double, protein: Double, fat: Double) {
        guard let url = URL(string: "https://api.logmeal.es/v2/nutrition/recipe/nutritionalInfo") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["imageId": Int(imageId) ?? 0])
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "no response body"
            throw NSError(domain: "LogMeal", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: "LogMeal nutrition error: \(bodyText)"])
        }
        
        let decoded = try JSONDecoder().decode(LogMealNutritionResponse.self, from: data)
        let carbs = decoded.nutritionalInfo?.totalNutrients?.carbohydrates?.quantity ?? 0
        let protein = decoded.nutritionalInfo?.totalNutrients?.protein?.quantity ?? 0
        let fat = decoded.nutritionalInfo?.totalNutrients?.fat?.quantity ?? 0
        return (carbs, protein, fat)
    }
    
    // Public entry point matching the same shape used by Gemini/OpenAI/Anthropic clients
    func analyzeMealPhoto(imageData: Data) async throws -> (foodName: String, carbs: Double, protein: Double, fat: Double) {
        let (imageId, foodName) = try await recognizeImage(imageData: imageData)
        let (carbs, protein, fat) = try await fetchNutrition(imageId: imageId)
        return (foodName, carbs, protein, fat)
    }
}

struct LogMealRecognitionResponse: Decodable {
    let imageId: Int?
    let segmentationResults: [LogMealSegment]?
}

struct LogMealSegment: Decodable {
    let recognitionResults: [LogMealRecognition]?
}

struct LogMealRecognition: Decodable {
    let name: String?
}

struct LogMealNutritionResponse: Decodable {
    let nutritionalInfo: LogMealNutritionalInfo?
}

struct LogMealNutritionalInfo: Decodable {
    let totalNutrients: LogMealTotalNutrients?
}

struct LogMealTotalNutrients: Decodable {
    let carbohydrates: LogMealNutrient?
    let protein: LogMealNutrient?
    let fat: LogMealNutrient?
    
    enum CodingKeys: String, CodingKey {
        case carbohydrates = "CHOCDF"
        case protein = "PROCNT"
        case fat = "FAT"
    }
}

struct LogMealNutrient: Decodable {
    let quantity: Double?
}
