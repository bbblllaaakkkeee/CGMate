//
//  WatchNightscout.swift
//  CGMate
//
//  Lets the Watch app and complication refresh straight from Nightscout.
//  This file is identical in the Watch app and Watch complication targets.
//

import Foundation

enum WatchNightscout {
    private struct Raw: Decodable {
        let sgv: Int?
        let date: Double?
    }

    static func fetch(url: String, secret: String, hours: Int) async -> [WatchReading]? {
        let base = url.hasSuffix("/") ? String(url.dropLast()) : url
        let count = hours * 12 + 6
        guard let endpoint = URL(string: "\(base)/api/v1/entries.json?count=\(count)") else { return nil }
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.setValue(secret, forHTTPHeaderField: "api-secret")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let raw = try? JSONDecoder().decode([Raw].self, from: data) else { return nil }
        return raw
            .compactMap { entry -> WatchReading? in
                guard let sgv = entry.sgv, let date = entry.date else { return nil }
                return WatchReading(t: date / 1000, v: sgv)
            }
            .sorted { $0.t < $1.t }
    }
}
