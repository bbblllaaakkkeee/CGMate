//
//  MiddleTabStyle.swift
//  CGMate
//
//  Configurable layouts for CGMate's middle tab, switchable in Settings.
//

import SwiftUI

enum MiddleTabStyle: String, CaseIterable, Identifiable {
    case actionHub
    case instantDock
    case splitMode
    case trioCoPilot
    case classic

    static let storageKey = "middleTabStyle"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .actionHub: return "Fuel & Chat (Action Hub)"
        case .instantDock: return "Ask CGMate (Instant Dock)"
        case .splitMode: return "Plate & Chat (2-Mode Split)"
        case .trioCoPilot: return "Trio Co-Pilot (Bolus Prep)"
        case .classic: return "Classic Messages"
        }
    }

    var subtitle: String {
        switch self {
        case .actionHub: return "4 Liquid Glass quick-action tiles on top + recent chats below."
        case .instantDock: return "Distraction-free prompt & photo/barcode dock with History in the corner."
        case .splitMode: return "Top pill cleanly separates Food Lookup from Conversations."
        case .trioCoPilot: return "Live BG pill + multi-item meal tray + sticky Copy & Open Trio."
        case .classic: return "Original conversation list only."
        }
    }

    var navTitle: String {
        switch self {
        case .actionHub: return "Fuel & Chat"
        case .instantDock: return "Ask CGMate"
        case .splitMode: return "Plate & Chat"
        case .trioCoPilot: return "Trio Co-Pilot"
        case .classic: return "Messages"
        }
    }

    var tabIcon: String {
        switch self {
        case .actionHub: return "fork.knife.circle.fill"
        case .instantDock: return "sparkle.magnifyingglass"
        case .splitMode: return "takeoutbag.and.cup.and.straw.fill"
        case .trioCoPilot: return "arrow.up.forward.app.fill"
        case .classic: return "bubble.left.and.bubble.right.fill"
        }
    }

    static var current: MiddleTabStyle {
        let raw = UserDefaults.standard.string(forKey: storageKey) ?? ""
        return MiddleTabStyle(rawValue: raw) ?? .actionHub
    }
}
