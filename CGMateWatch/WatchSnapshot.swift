//
//  WatchSnapshot.swift
//  CGMate
//
//  The data the iPhone sends to the Watch app and complication.
//  This file is identical in the iPhone app, Watch app and Watch complication targets.
//

import SwiftUI

struct WatchReading: Codable, Hashable {
    var t: Double
    var v: Int
}

struct WatchSnapshot: Codable {
    var readings: [WatchReading] = []
    var low = 70
    var high = 180
    var lowHex = "FF4D59"
    var midHex = "4DD98C"
    var highHex = "BF66FF"
    var accentHex = "8C59F2"
    var tirToday = 0
    var tirGoal = 70
    var nsURL = ""
    var nsSecret = ""
    var directRefresh = true
    var chartHours = 3
    var showArrow = true
    var tapRefresh: Bool? = nil
    var updated: Double = 0
    var unitMmol: Bool? = nil

    static let suite = "group.CGMate"
    static let storageKey = "watchSnapshot"

    static func load() -> WatchSnapshot {
        guard let data = UserDefaults(suiteName: suite)?.data(forKey: storageKey),
              let snapshot = try? JSONDecoder().decode(WatchSnapshot.self, from: data) else {
            return WatchSnapshot()
        }
        return snapshot
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: Self.suite)?.set(data, forKey: Self.storageKey)
    }

    static var sample: WatchSnapshot {
        var snapshot = WatchSnapshot()
        let now = Date().timeIntervalSince1970
        snapshot.readings = (0..<40).map { index in
            let value = 125 + Int(45 * sin(Double(index) / 6))
            return WatchReading(t: now - Double(39 - index) * 300, v: value)
        }
        snapshot.tirToday = 78
        return snapshot
    }

    var latest: WatchReading? { readings.last }

    func fmt(_ mgdl: Int) -> String {
        unitMmol == true ? String(format: "%.1f", Double(mgdl) / 18.0182) : String(mgdl)
    }

    func fmtDelta(_ delta: Int) -> String {
        let text = fmt(abs(delta))
        return delta >= 0 ? "+\(text)" : "-\(text)"
    }

    func ageMinutes(at date: Date = Date()) -> Int? {
        guard let latest else { return nil }
        return max(0, Int((date.timeIntervalSince1970 - latest.t) / 60))
    }

    func isStale(at date: Date = Date()) -> Bool {
        (ageMinutes(at: date) ?? 999) > 20
    }

    var delta: Int? {
        guard readings.count >= 2 else { return nil }
        return readings[readings.count - 1].v - readings[readings.count - 2].v
    }

    private var slopePerMinute: Double? {
        guard let last = readings.last,
              let reference = readings.last(where: { last.t - $0.t >= 600 }) else { return nil }
        let minutes = (last.t - reference.t) / 60
        guard minutes > 0, minutes <= 45 else { return nil }
        return Double(last.v - reference.v) / minutes
    }

    var arrowSymbol: String? {
        guard let slope = slopePerMinute else { return nil }
        if slope >= 2 { return "arrow.up" }
        if slope >= 1 { return "arrow.up.right" }
        if slope > -1 { return "arrow.right" }
        if slope > -2 { return "arrow.down.right" }
        return "arrow.down"
    }

    var arrowText: String {
        switch arrowSymbol {
        case "arrow.up": return "↑"
        case "arrow.up.right": return "↗"
        case "arrow.right": return "→"
        case "arrow.down.right": return "↘"
        case "arrow.down": return "↓"
        default: return ""
        }
    }

    func color(for value: Int) -> Color {
        if value < low { return Color(hex: lowHex) }
        if value > high { return Color(hex: highHex) }
        return Color(hex: midHex)
    }

    func recent(hours: Int, at date: Date = Date()) -> [WatchReading] {
        let cutoff = date.timeIntervalSince1970 - Double(hours) * 3600
        return readings.filter { $0.t >= cutoff }
    }

    func yDomain(for points: [WatchReading]) -> ClosedRange<Int> {
        let minValue = points.map(\.v).min() ?? low
        let maxValue = points.map(\.v).max() ?? high
        return min(40, minValue - 10)...max(high + 40, maxValue + 10)
    }
}

extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
