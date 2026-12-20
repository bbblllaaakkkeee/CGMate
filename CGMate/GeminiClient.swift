//
//  GeminiClient.swift
//  CGMate
//
//  Created by Blake K on 7/31/26.
//


import Foundation

class GeminiClient {
    let apiKey: String
    
    init(apiKey: String) {
        self.apiKey = apiKey
    }
    
    func generate(instructions: String, prompt: String) async throws -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=\(apiKey)") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "system_instruction": ["parts": [["text": instructions]]],
            "contents": [["parts": [["text": prompt]]]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "no response body"
            throw NSError(domain: "Gemini", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: "Gemini error: \(bodyText)"])
        }
        
        let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
        return decoded.candidates?.first?.content.parts.first?.text ?? "No response from Gemini."
    }
    
    // Vision: analyze a meal photo, return a raw text description the caller can parse
    func analyzeMealPhoto(imageData: Data, userNote: String) async throws -> String {
        try await analyzeMealPhotos(images: [imageData], userNote: userNote)
    }

    func analyzeMealPhotos(images: [Data], userNote: String) async throws -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=\(apiKey)") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let angleNote = images.count > 1 ? " Multiple angles (\(images.count) photos) of the SAME meal are attached to help judge bowl/plate depth and portion volume." : ""
        let systemPrompt = """
        You are a nutrition estimator. Look at the meal photo(s) and identify EACH distinct food item separately (e.g. a plate with chicken, rice, and broccoli should be 3 separate items, not one combined item).\(angleNote) Respond with ONLY a compact JSON object, no other text, in this exact format:
        {"items": [{"foodName": "generic USDA-searchable food name", "portionGrams": 150, "carbs": 30, "protein": 25, "fat": 5, "fiber": 3}]}
        Keep foodName simple and generic, since it may be used to search a nutrition database. List every distinct food you can identify, even small side items.
        """
        
        var parts: [[String: Any]] = [["text": userNote.isEmpty ? "Estimate the nutrition for this meal." : userNote]]
        for data in images {
            parts.append(["inline_data": ["mime_type": "image/jpeg", "data": data.base64EncodedString()]])
        }
        
        let body: [String: Any] = [
            "system_instruction": ["parts": [["text": systemPrompt]]],
            "contents": [["parts": parts]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "no response body"
            throw NSError(domain: "Gemini", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: "Gemini error: \(bodyText)"])
        }
        
        let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
        return decoded.candidates?.first?.content.parts.first?.text ?? "{}"
    }
}

struct GeminiResponse: Decodable {
    let candidates: [GeminiCandidate]?
}

struct GeminiCandidate: Decodable {
    let content: GeminiContent
}

struct GeminiContent: Decodable {
    let parts: [GeminiPart]
}

struct GeminiPart: Decodable {
    let text: String?
}
