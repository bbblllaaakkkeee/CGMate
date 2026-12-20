//
//  GlucoseThresholds.swift
//  CGMate
//
//  Your target range, used everywhere in the app.
//

import Foundation

enum GlucoseThresholds {
    static let lowKey = "rangeLow"
    static let highKey = "rangeHigh"

    static var low: Int {
        let value = UserDefaults.standard.integer(forKey: lowKey)
        return value == 0 ? 70 : value
    }

    static var high: Int {
        let value = UserDefaults.standard.integer(forKey: highKey)
        return value == 0 ? 180 : value
    }

    static var label: String { "\(low)-\(high)" }
}
