//
//  Color.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//


import SwiftUI

enum ColorTheme: Int, CaseIterable {
    case teal, blue, coral, purple, green, orange
    
    var color: Color {
        switch self {
        case .teal: return .teal
        case .blue: return .blue
        case .coral: return Color(red: 1.0, green: 0.45, blue: 0.4)
        case .purple: return .purple
        case .green: return .green
        case .orange: return .orange
        }
    }
    
    var name: String {
        switch self {
        case .teal: return "Teal"
        case .blue: return "Blue"
        case .coral: return "Coral"
        case .purple: return "Purple"
        case .green: return "Green"
        case .orange: return "Orange"
        }
    }
    
    var gradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.55, green: 0.35, blue: 0.95), Color(red: 0.25, green: 0.55, blue: 1.0)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

enum GlucoseZone {
    case low, inRange, high

    static func zone(for value: Int) -> GlucoseZone {
        if value < GlucoseThresholds.low { return .low }
        if value > GlucoseThresholds.high { return .high }
        return .inRange
    }

    var color: Color {
        switch self {
        case .low: return Color(hex: ChartPrefs.shared.lowHex)
        case .inRange: return Color(hex: ChartPrefs.shared.midHex)
        case .high: return Color(hex: ChartPrefs.shared.highHex)
        }
    }
}
