//
//  TrioHandoff.swift
//  CGMate
//
//  Writes meal macros to the shared App Group container (and clipboard fallback)
//  and opens the configured DIY insulin app.
//

import UIKit

enum InsulinAppTarget: String, CaseIterable, Identifiable {
    case trio
    case loop
    case iaps
    case tai
    case custom

    static let targetKey = "insulinAppHandoffTarget"
    static let customSchemeKey = "insulinAppCustomScheme"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .trio: return "Trio"
        case .loop: return "Loop"
        case .iaps: return "iAPS"
        case .tai: return "Tai"
        case .custom: return "Custom URL Scheme"
        }
    }

    var defaultScheme: String {
        switch self {
        case .trio: return "triohandoff"
        case .loop: return "loop"
        case .iaps: return "iaps"
        case .tai: return "tai"
        case .custom: return ""
        }
    }

    static var current: InsulinAppTarget {
        let raw = UserDefaults.standard.string(forKey: targetKey) ?? ""
        return InsulinAppTarget(rawValue: raw) ?? .trio
    }

    static var currentAppName: String {
        let target = current
        if target == .custom {
            let custom = (UserDefaults.standard.string(forKey: customSchemeKey) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return custom.isEmpty ? "Loop App" : custom
        }
        return target.displayName
    }

    static var currentScheme: String? {
        let target = current
        let rawScheme = target == .custom
            ? (UserDefaults.standard.string(forKey: customSchemeKey) ?? "")
            : target.defaultScheme
        let cleaned = rawScheme
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "://", with: "")
        return cleaned.isEmpty ? nil : cleaned
    }
}

private struct HandoffMealPayload: Codable {
    let requestID: String
    let carbs: Int
    let fat: Int
    let protein: Int
    let note: String
    let timestamp: TimeInterval
}

@MainActor enum TrioHandoff {
    private static let sharedAppGroupID = "group.org.nightscout.PQ7XNTWV75.trio.trio-app-group"
    private static let payloadKey = "cgmate_pending_meal_handoff"

    static var targetAppName: String {
        InsulinAppTarget.currentAppName
    }

    static func send(carbs: Double, fat: Double = 0, protein: Double = 0, mealName: String = "Meal") {
        let roundedCarbs = max(0, Int(carbs.rounded()))
        let roundedFat = max(0, Int(fat.rounded()))
        let roundedProtein = max(0, Int(protein.rounded()))
        let requestID = UUID().uuidString

        let payload = HandoffMealPayload(
            requestID: requestID,
            carbs: roundedCarbs,
            fat: roundedFat,
            protein: roundedProtein,
            note: mealName,
            timestamp: Date().timeIntervalSince1970
        )

        if let defaults = UserDefaults(suiteName: sharedAppGroupID),
           let data = try? JSONEncoder().encode(payload)
        {
            defaults.set(data, forKey: payloadKey)
        }

        // Clipboard fallback for apps without App Group auto-fill.
        UIPasteboard.general.string = "\(roundedCarbs)"
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        PreBolusTimerStore.shared.startIfEnabled(mealName: mealName)

        if let scheme = InsulinAppTarget.currentScheme {
            let targetURL: URL? = if InsulinAppTarget.current == .trio {
                URL(string: "\(scheme)://meal?id=\(requestID)")
            } else {
                URL(string: "\(scheme)://")
            }
            if let targetURL {
                UIApplication.shared.open(targetURL)
            }
        }
    }
}
