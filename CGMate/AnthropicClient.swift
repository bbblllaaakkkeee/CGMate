//
//  AnthropicClient.swift
//  CGMate
//
//  Created by Blake K on 8/2/26.
//


import Foundation

class AnthropicClient {
    let apiKey: String
    let model = "claude-haiku-4-5-20251001"
    
    init(apiKey: String) {
        self.apiKey = apiKey
    }
    
    func generate(instructions: String, prompt: String) async throws -> String {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "system": instructions,
            "messages": [
                ["role": "user", "content": prompt]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "no response body"
            throw NSError(domain: "Anthropic", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: "Anthropic error: \(bodyText)"])
        }
        
        let decoded = try JSONDecoder().decode(AnthropicMessageResponse.self, from: data)
        return decoded.content?.first?.text ?? "No response received."
    }
    
    func analyzeMealPhoto(imageData: Data, userNote: String) async throws -> String {
        try await analyzeMealPhotos(images: [imageData], userNote: userNote)
    }

    func analyzeMealPhotos(images: [Data], userNote: String) async throws -> String {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let angleNote = images.count > 1 ? " Multiple angles (\(images.count) photos) of the SAME meal are attached to help judge bowl/plate depth and portion volume." : ""
        let prompt = """
        You are a nutrition estimator. Look at the meal photo(s) and identify EACH distinct food item separately (e.g. a plate with chicken, rice, and broccoli should be 3 separate items, not one combined item).\(angleNote)
        Additional context from the user: \(userNote.isEmpty ? "none" : userNote)

        Respond ONLY with valid JSON in this exact format, no other text:
        {"items": [{"foodName": "string", "carbs": number, "protein": number, "fat": number, "fiber": number, "portionGrams": number}]}
        List every distinct food you can identify, even small side items.
        """

        var contentBlocks: [[String: Any]] = images.map { data in
            [
                "type": "image",
                "source": [
                    "type": "base64",
                    "media_type": "image/jpeg",
                    "data": data.base64EncodedString()
                ]
            ]
        }
        contentBlocks.append(["type": "text", "text": prompt])
        
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 512,
            "messages": [
                [
                    "role": "user",
                    "content": contentBlocks
                ]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "no response body"
            throw NSError(domain: "Anthropic", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: "Anthropic error: \(bodyText)"])
        }
        
        let decoded = try JSONDecoder().decode(AnthropicMessageResponse.self, from: data)
        return decoded.content?.first?.text ?? "{}"
    }
}

struct AnthropicMessageResponse: Decodable {
    let content: [AnthropicContentBlock]?
}

struct AnthropicContentBlock: Decodable {
    let text: String?
}
