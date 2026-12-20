//
//  ChartPrefs.swift
//  CGMate
//
//  Colors and chart options you can change. Observable, so every screen updates live.
//

import SwiftUI
import UIKit

@Observable
final class ChartPrefs {
    static let shared = ChartPrefs()

    private static func text(_ key: String, _ fallback: String) -> String {
        UserDefaults.standard.string(forKey: key) ?? fallback
    }

    private static func flag(_ key: String, _ fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
    }

    private static func number(_ key: String, _ fallback: Double) -> Double {
        UserDefaults.standard.object(forKey: key) as? Double ?? fallback
    }

    private func store(_ key: String, _ value: Any) {
        UserDefaults.standard.set(value, forKey: key)
        WatchBridge.shared.repush()
    }

    var lowHex = ChartPrefs.text("colorLow", "FF4D59") { didSet { store("colorLow", lowHex) } }
    var midHex = ChartPrefs.text("colorMid", "4DD98C") { didSet { store("colorMid", midHex) } }
    var highHex = ChartPrefs.text("colorHigh", "BF66FF") { didSet { store("colorHigh", highHex) } }

    // "theme" gradient, "single" color, or "zones" (colored dots over a soft line)
    var lineMode = ChartPrefs.text("chartLineMode", "theme") { didSet { store("chartLineMode", lineMode) } }
    var lineHex = ChartPrefs.text("chartLineHex", "8C59F2") { didSet { store("chartLineHex", lineHex) } }
    var lineWidth = ChartPrefs.number("chartLineWidth", 2) { didSet { store("chartLineWidth", lineWidth) } }
    var smooth = ChartPrefs.flag("chartSmooth", true) { didSet { store("chartSmooth", smooth) } }

    var showRange = ChartPrefs.flag("chartShowRange", true) { didSet { store("chartShowRange", showRange) } }
    var showTarget = ChartPrefs.flag("chartShowTarget", true) { didSet { store("chartShowTarget", showTarget) } }
    var target = Int(ChartPrefs.number("chartTarget", 140)) { didSet { store("chartTarget", Double(target)) } }

    var showMeals = ChartPrefs.flag("chartShowMeals", true) { didSet { store("chartShowMeals", showMeals) } }
    var showInsulin = ChartPrefs.flag("chartShowInsulin", true) { didSet { store("chartShowInsulin", showInsulin) } }
    var showChanges = ChartPrefs.flag("chartShowChanges", true) { didSet { store("chartShowChanges", showChanges) } }
    var showLabels = ChartPrefs.flag("chartShowLabels", true) { didSet { store("chartShowLabels", showLabels) } }
    var mealHex = ChartPrefs.text("chartMealHex", "FF9500") { didSet { store("chartMealHex", mealHex) } }
    var insulinHex = ChartPrefs.text("chartInsulinHex", "0A84FF") { didSet { store("chartInsulinHex", insulinHex) } }

    var yMax = Int(ChartPrefs.number("chartYMax", 0)) { didSet { store("chartYMax", Double(yMax)) } }

    func lineStyle(theme: ColorTheme) -> AnyShapeStyle {
        switch lineMode {
        case "single": return AnyShapeStyle(Color(hex: lineHex))
        case "zones": return AnyShapeStyle(theme.color.opacity(0.35))
        default: return AnyShapeStyle(theme.gradient)
        }
    }

    func resetColors() {
        lowHex = "FF4D59"
        midHex = "4DD98C"
        highHex = "BF66FF"
    }

    func resetAll() {
        resetColors()
        lineMode = "theme"
        lineHex = "8C59F2"
        lineWidth = 2
        smooth = true
        showRange = true
        showTarget = true
        target = 140
        showMeals = true
        showInsulin = true
        showChanges = true
        showLabels = true
        mealHex = "FF9500"
        insulinHex = "0A84FF"
        yMax = 0
    }
}

extension Color {
    var hexString: String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(format: "%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }
}
