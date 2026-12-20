//
//  OpenAI.swift
//  CGMate
//
//  Created by Blake K on 8/2/26.
//


import Foundation

class OpenAIClient {
    let apiKey: String
    
    init(apiKey: String) {
        self.apiKey = apiKey
    }
    
    func generate(instructions: String, prompt: String) async throws -> String {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "model": "gpt-4o-mini",
            "messages": [
                ["role": "system", "content": instructions],
                ["role": "user", "content": prompt]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        
        let decoded = try JSONDecoder().decode(OpenAIResponse.self, from: data)
        return decoded.choices?.first?.message.content ?? "No response from OpenAI."
    }
    
    // Vision: analyze a meal photo, return a raw text description the caller can parse
    func analyzeMealPhoto(imageData: Data, userNote: String) async throws -> String {
        try await analyzeMealPhotos(images: [imageData], userNote: userNote)
    }

    func analyzeMealPhotos(images: [Data], userNote: String) async throws -> String {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let angleNote = images.count > 1 ? " Multiple angles (\(images.count) photos) of the SAME meal are attached to help judge bowl/plate depth and portion volume." : ""
        let systemPrompt = """
        You are a nutrition estimator. Look at the meal photo(s) and identify EACH distinct food item separately (e.g. a plate with chicken, rice, and broccoli should be 3 separate items, not one combined item).\(angleNote) Respond with ONLY a compact JSON object, no other text, in this exact format:
        {"items": [{"foodName": "generic USDA-searchable food name", "portionGrams": 150, "carbs": 30, "protein": 25, "fat": 5, "fiber": 3}]}
        Keep foodName simple and generic, since it may be used to search a nutrition database. List every distinct food you can identify, even small side items.
        """
        
        var userContent: [[String: Any]] = [
            ["type": "text", "text": userNote.isEmpty ? "Estimate the nutrition for this meal." : userNote]
        ]
        for data in images {
            userContent.append(["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(data.base64EncodedString())"]])
        }
        
        let body: [String: Any] = [
            "model": "gpt-4o-mini",
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userContent]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        
        let decoded = try JSONDecoder().decode(OpenAIResponse.self, from: data)
        return decoded.choices?.first?.message.content ?? "{}"
    }
}

struct OpenAIResponse: Decodable {
    let choices: [OpenAIChoice]?
}

struct OpenAIChoice: Decodable {
    let message: OpenAIMessage
}

struct OpenAIMessage: Decodable {
    let content: String
}
