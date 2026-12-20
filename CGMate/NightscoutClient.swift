//
//  NightscoutClient.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//



import Foundation
import CryptoKit

// MARK: - App-facing data models

struct GlucoseEntry: Identifiable, Equatable {
    let id: UUID
    let sgv: Int
    let date: Date
    
    init(sgv: Int, date: Date) {
        self.id = UUID()
        self.sgv = sgv
        self.date = date
    }
}

struct Treatment: Identifiable, Equatable {
    let id: UUID
    let carbs: Double?
    let insulin: Double?
    let date: Date
    let notes: String?
    let protein: Double?
    let fat: Double?
    
    init(carbs: Double?, insulin: Double?, date: Date, notes: String? = nil, protein: Double? = nil, fat: Double? = nil) {
        self.id = UUID()
        self.carbs = carbs
        self.insulin = insulin
        self.date = date
        self.notes = notes
        self.protein = protein
        self.fat = fat
    }
}

// Nightscout timestamps in created_at commonly include fractional seconds
// (e.g. 2026-08-20T10:15:23.000Z), which ISO8601DateFormatter can't parse with
// its default options. This tries fractional seconds first, then falls back
// to the plain format, so treatments no longer get silently dropped.
private func parseNightscoutDate(_ string: String) -> Date? {
    let withFractional = ISO8601DateFormatter()
    withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = withFractional.date(from: string) {
        return date
    }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: string)
}

enum NightscoutError: LocalizedError {
    case noAddress
    case badAddress
    case unauthorized
    case notFound
    case server(Int)
    case timedOut
    case offline
    case notNightscout

    var errorDescription: String? {
        switch self {
        case .noAddress: return "No Nightscout address is set."
        case .badAddress: return "The Nightscout address isn't a valid web address."
        case .unauthorized: return "Nightscout rejected the API secret. Retype it in Options."
        case .notFound: return "Nothing was found at that address. Check the Nightscout URL."
        case .server(let code): return "The Nightscout server returned an error (\(code))."
        case .timedOut: return "Nightscout took too long to answer. Try again in a minute."
        case .offline: return "No internet connection."
        case .notNightscout: return "That address answered, but not like a Nightscout site. Check the URL."
        }
    }
}

class NightscoutClient {
    let baseURL: String
    let apiSecret: String

    // Short timeouts so a slow server fails clearly instead of hanging the app.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    init(baseURL: String, apiSecret: String) {
        self.baseURL = Self.normalize(baseURL)
        self.apiSecret = apiSecret.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Cleans up what people type or paste: spaces, a missing https://, trailing slashes,
    // and extra paths like /api/v1 or a #token fragment.
    static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") {
            s = "https://" + s
        }
        if let hash = s.firstIndex(of: "#") { s = String(s[..<hash]) }
        if let q = s.firstIndex(of: "?") { s = String(s[..<q]) }
        if let range = s.range(of: "/api/", options: .caseInsensitive) { s = String(s[..<range.lowerBound]) }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    // Nightscout's documented header value is the SHA-1 hash of API_SECRET.
    // Some servers also accept the plain secret, so that is the fallback.
    private var hashedSecret: String {
        if apiSecret.count == 40, apiSecret.allSatisfy({ $0.isHexDigit }) { return apiSecret.lowercased() }
        let digest = Insecure.SHA1.hash(data: Data(apiSecret.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func url(_ path: String) throws -> URL {
        guard !baseURL.isEmpty else { throw NightscoutError.noAddress }
        guard let url = URL(string: baseURL + path), url.host != nil else { throw NightscoutError.badAddress }
        return url
    }

    // Sends a request with the hashed secret, retries once with the plain secret on 401/403,
    // and turns HTTP and network failures into clear messages.
    private func send(_ base: URLRequest) async throws -> Data {
        var attempts: [String?] = apiSecret.isEmpty ? [nil] : [hashedSecret]
        if !apiSecret.isEmpty && hashedSecret != apiSecret { attempts.append(apiSecret) }
        var lastStatus = 0
        for header in attempts {
            var request = base
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if let header { request.setValue(header, forHTTPHeaderField: "api-secret") }
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await Self.session.data(for: request)
            } catch let error as URLError {
                switch error.code {
                case .timedOut: throw NightscoutError.timedOut
                case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: throw NightscoutError.offline
                case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .unsupportedURL: throw NightscoutError.notFound
                default: throw error
                }
            }
            guard let http = response as? HTTPURLResponse else { throw NightscoutError.notNightscout }
            lastStatus = http.statusCode
            if (200...299).contains(http.statusCode) { return data }
            if http.statusCode == 401 || http.statusCode == 403 { continue }
            if http.statusCode == 404 { throw NightscoutError.notFound }
            throw NightscoutError.server(http.statusCode)
        }
        throw lastStatus == 0 ? NightscoutError.notNightscout : NightscoutError.unauthorized
    }

    private func get<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        let data = try await send(URLRequest(url: try url(path)))
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw NightscoutError.notNightscout
        }
    }

    // MARK: - Connection test

    // Reads the newest reading. Proves the address works and the secret can read data.
    func testConnection() async throws -> Date? {
        let raw = try await get("/api/v1/entries.json?count=1", as: [RawEntry].self)
        guard let ms = raw.first?.date else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
    }

    // MARK: - Entries (glucose readings)

    func fetchEntries(days: Int = 3) async throws -> [GlucoseEntry] {
        let count = days * 288
        let raw = try await get("/api/v1/entries.json?count=\(count)", as: [RawEntry].self)
        return raw.compactMap { entry in
            guard let sgv = entry.sgv, let dateMs = entry.date else { return nil }
            return GlucoseEntry(sgv: sgv, date: Date(timeIntervalSince1970: dateMs / 1000))
        }
    }

    // MARK: - Treatments (carbs/insulin logs)

    // Fetches treatments by date range instead of a flat document count, so bolus/carb entries
    // aren't pushed out of the window by frequent temp basal logging from closed-loop systems.
    func fetchTreatments(days: Int = 90) async throws -> [Treatment] {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let cutoffString = ISO8601DateFormatter().string(from: cutoffDate)
        guard let encodedDate = cutoffString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
            throw NightscoutError.badAddress
        }
        let raw = try await get("/api/v1/treatments.json?find%5Bcreated_at%5D%5B%24gte%5D=\(encodedDate)&count=100000", as: [RawTreatment].self)
        return raw.compactMap { t in
            guard let dateString = t.created_at,
                  let date = parseNightscoutDate(dateString) else { return nil }
            return Treatment(carbs: t.carbs, insulin: t.insulin, date: date, notes: t.notes, protein: t.protein, fat: t.fat)
        }
    }

    func logTreatment(carbs: Double?, insulin: Double?, notes: String? = nil, protein: Double? = nil, fat: Double? = nil, fiber: Double? = nil, date: Date = Date()) async throws {
        var request = URLRequest(url: try url("/api/v1/treatments"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "eventType": "Meal Bolus",
            "created_at": ISO8601DateFormatter().string(from: date),
            "enteredBy": "CGMate"
        ]
        if let carbs = carbs { body["carbs"] = carbs }
        if let insulin = insulin { body["insulin"] = insulin }
        if let notes = notes { body["notes"] = notes }
        if let protein = protein { body["protein"] = protein }
        if let fat = fat { body["fat"] = fat }
        if let fiber = fiber { body["fiber"] = fiber }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        _ = try await send(request)
    }

    // MARK: - Profile (basal rates, I:C ratio, ISF, targets)

    func fetchProfile() async throws -> PumpProfile? {
        let raw = try await get("/api/v1/profile.json", as: [RawProfileDoc].self)
        guard let latest = raw.first,
              let store = latest.store,
              let defaultName = latest.defaultProfile,
              let profile = store[defaultName] else {
            return nil
        }
        return profile
    }

    // MARK: - Device status (pump battery, reservoir, loop/basal state)

    func fetchDeviceStatus(count: Int = 1) async throws -> DeviceStatus? {
        let raw = try await get("/api/v1/devicestatus.json?count=\(count)", as: [DeviceStatus].self)
        return raw.first
    }
}

// MARK: - Raw decoding models

struct RawEntry: Decodable {
    let sgv: Int?
    let date: Double?
}

struct RawTreatment: Decodable {
    let carbs: Double?
    let insulin: Double?
    let created_at: String?
    let notes: String?
    let protein: Double?
    let fat: Double?
}

struct RawProfileDoc: Decodable {
    let defaultProfile: String?
    let store: [String: PumpProfile]?
}

struct PumpProfile: Decodable {
    let dia: Double?
    let carbratio: [ProfileEntry]?
    let sens: [ProfileEntry]?
    let basal: [ProfileEntry]?
    let target_low: [ProfileEntry]?
    let target_high: [ProfileEntry]?
    
    // Human-readable summary for feeding to the AI
    var summary: String {
        var lines: [String] = []
        if let dia = dia { lines.append("Insulin duration of action: \(dia)h") }
        if let carbratio = carbratio, !carbratio.isEmpty {
            let ratios = carbratio.map { "\($0.time): 1 unit per \($0.value)g" }.joined(separator: ", ")
            lines.append("Carb ratios: \(ratios)")
        }
        if let sens = sens, !sens.isEmpty {
            let sensitivities = sens.map { "\($0.time): \($0.value) mg/dL per unit" }.joined(separator: ", ")
            lines.append("Insulin sensitivity factor: \(sensitivities)")
        }
        if let basal = basal, !basal.isEmpty {
            let rates = basal.map { "\($0.time): \($0.value) u/hr" }.joined(separator: ", ")
            lines.append("Basal rates: \(rates)")
        }
        if let low = target_low?.first?.value, let high = target_high?.first?.value {
            lines.append("Target range: \(low)-\(high) mg/dL")
        }
        return lines.isEmpty ? "No profile data available." : lines.joined(separator: "\n")
    }
}

struct ProfileEntry: Decodable {
    let time: String
    let value: Double
}

struct DeviceStatus: Decodable {
    let pump: PumpStatus?
    let created_at: String?
    
    var summary: String {
        guard let pump = pump else { return "No pump status available." }
        var parts: [String] = []
        if let reservoir = pump.reservoir { parts.append("Reservoir: \(reservoir)u remaining") }
        if let battery = pump.battery?.percent { parts.append("Pump battery: \(battery)%") }
        if let status = pump.status?.status { parts.append("Status: \(status)") }
        return parts.isEmpty ? "No pump status available." : parts.joined(separator: ", ")
    }
}

struct PumpStatus: Decodable {
    let reservoir: Double?
    let battery: BatteryStatus?
    let status: PumpStatusDetail?
}

struct BatteryStatus: Decodable {
    let percent: Int?
}

struct PumpStatusDetail: Decodable {
    let status: String?
}
