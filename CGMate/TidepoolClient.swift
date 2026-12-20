//
//  TidepoolClient.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//
import Foundation

class TidepoolClient {
    let email: String
    let password: String
    var sessionToken: String?
    var userId: String?
    
    init(email: String, password: String) {
        self.email = email
        self.password = password
    }
    
    func login() async throws {
        guard let url = URL(string: "https://api.tidepool.org/auth/login") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let credentials = "\(email):\(password)"
        let encoded = Data(credentials.utf8).base64EncodedString()
        request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await NetSession.fast.data(for: request)
        guard let http = response as? HTTPURLResponse,
              let token = http.value(forHTTPHeaderField: "x-tidepool-session-token") else {
            throw URLError(.userAuthenticationRequired)
        }
        
        self.sessionToken = token
        
        struct LoginResponse: Decodable { let userid: String }
        let loginResponse = try JSONDecoder().decode(LoginResponse.self, from: data)
        self.userId = loginResponse.userid
    }
    
    // MARK: - Glucose (cbg)
    
    func fetchEntries(daysBack: Int = 3) async throws -> [GlucoseEntry] {
        guard let token = sessionToken, let userId = userId else {
            try await login()
            return try await fetchEntries(daysBack: daysBack)
        }
        
        let startString = startDateString(daysBack: daysBack)
        guard let url = URL(string: "https://api.tidepool.org/data/\(userId)?type=cbg&startDate=\(startString)") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.setValue(token, forHTTPHeaderField: "x-tidepool-session-token")
        
        let (data, _) = try await NetSession.fast.data(for: request)
        let raw = try JSONDecoder().decode([TidepoolReading].self, from: data)
        let formatter = ISO8601DateFormatter()
        
        return raw.compactMap { reading in
            guard let date = formatter.date(from: reading.time) else { return nil }
            let sgv = Int((reading.value * 18.0).rounded())
            return GlucoseEntry(sgv: sgv, date: date)
        }
    }
    
    // MARK: - Insulin (bolus + basal, merged into Treatment)
    
    func fetchInsulinData(daysBack: Int = 3) async throws -> [Treatment] {
        guard let token = sessionToken, let userId = userId else {
            try await login()
            return try await fetchInsulinData(daysBack: daysBack)
        }
        
        let startString = startDateString(daysBack: daysBack)
        let formatter = ISO8601DateFormatter()
        
        // Bolus doses (meal + correction insulin)
        var treatments: [Treatment] = []
        
        if let bolusURL = URL(string: "https://api.tidepool.org/data/\(userId)?type=bolus,wizard&startDate=\(startString)") {
            var request = URLRequest(url: bolusURL)
            request.setValue(token, forHTTPHeaderField: "x-tidepool-session-token")
            let (data, _) = try await NetSession.fast.data(for: request)
            let raw = try JSONDecoder().decode([TidepoolBolus].self, from: data)
            
            treatments += raw.compactMap { bolus in
                guard let date = formatter.date(from: bolus.time) else { return nil }
                let units = bolus.normal ?? bolus.extended
                guard units != nil else { return nil }
                return Treatment(carbs: bolus.carbInput, insulin: units, date: date)
            }
        }
        
        // Basal rates actually delivered (rate over time, not just scheduled)
        if let basalURL = URL(string: "https://api.tidepool.org/data/\(userId)?type=basal&startDate=\(startString)") {
            var request = URLRequest(url: basalURL)
            request.setValue(token, forHTTPHeaderField: "x-tidepool-session-token")
            let (data, _) = try await NetSession.fast.data(for: request)
            if let raw = try? JSONDecoder().decode([TidepoolBasal].self, from: data) {
                treatments += raw.compactMap { basal in
                    guard let date = formatter.date(from: basal.time),
                          let rate = basal.rate, let duration = basal.duration else { return nil }
                    let unitsDelivered = rate * (Double(duration) / 3_600_000.0)
                    return Treatment(carbs: nil, insulin: unitsDelivered, date: date)
                }
            }
        }
        
        return treatments.sorted { $0.date > $1.date }
    }
    
    // MARK: - Pump settings (scheduled basal, ISF, I:C ratio, targets)
    
    func fetchPumpSettings() async throws -> TidepoolPumpSettings? {
        guard let token = sessionToken, let userId = userId else {
            try await login()
            return try await fetchPumpSettings()
        }
        
        guard let url = URL(string: "https://api.tidepool.org/data/\(userId)?type=pumpSettings&latest=true") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.setValue(token, forHTTPHeaderField: "x-tidepool-session-token")
        
        let (data, _) = try await NetSession.fast.data(for: request)
        let raw = try JSONDecoder().decode([TidepoolPumpSettings].self, from: data)
        return raw.first
    }
    
    private func startDateString(daysBack: Int) -> String {
        let startDate = Calendar.current.date(byAdding: .day, value: -daysBack, to: Date()) ?? Date()
        return ISO8601DateFormatter().string(from: startDate)
    }
}

// MARK: - Raw decoding models

struct TidepoolReading: Decodable {
    let value: Double
    let time: String
}

struct TidepoolBolus: Decodable {
    let time: String
    let normal: Double?
    let extended: Double?
    let carbInput: Double?
}

struct TidepoolBasal: Decodable {
    let time: String
    let rate: Double?
    let duration: Int?
}

struct TidepoolPumpSettings: Decodable {
    let time: String?
    let activeSchedule: String?
    let basalSchedules: [String: [TidepoolScheduleEntry]]?
    let carbRatio: [TidepoolScheduleEntry]?
    let insulinSensitivity: [TidepoolScheduleEntry]?
    let bgTarget: [TidepoolBGTarget]?
    
    var summary: String {
        var lines: [String] = []
        if let activeSchedule = activeSchedule, let schedule = basalSchedules?[activeSchedule], !schedule.isEmpty {
            let rates = schedule.map { "\(Self.formatTime($0.start)): \($0.rate ?? 0) u/hr" }.joined(separator: ", ")
            lines.append("Basal rates (\(activeSchedule)): \(rates)")
        }
        if let carbRatio = carbRatio, !carbRatio.isEmpty {
            let ratios = carbRatio.map { "\(Self.formatTime($0.start)): 1 unit per \($0.amount ?? 0)g" }.joined(separator: ", ")
            lines.append("Carb ratios: \(ratios)")
        }
        if let sens = insulinSensitivity, !sens.isEmpty {
            let sensitivities = sens.map { "\(Self.formatTime($0.start)): \($0.amount ?? 0) mg/dL per unit" }.joined(separator: ", ")
            lines.append("Insulin sensitivity factor: \(sensitivities)")
        }
        if let target = bgTarget?.first {
            lines.append("Target range: \(target.low ?? 0)-\(target.high ?? 0) mg/dL")
        }
        return lines.isEmpty ? "No pump settings available." : lines.joined(separator: "\n")
    }
    
    private static func formatTime(_ ms: Int?) -> String {
        guard let ms = ms else { return "00:00" }
        let hours = ms / 3_600_000
        let minutes = (ms % 3_600_000) / 60_000
        return String(format: "%02d:%02d", hours, minutes)
    }
}

struct TidepoolScheduleEntry: Decodable {
    let start: Int?
    let rate: Double?
    let amount: Double?
}

struct TidepoolBGTarget: Decodable {
    let start: Int?
    let low: Double?
    let high: Double?
}
