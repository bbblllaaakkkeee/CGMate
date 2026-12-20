//
//  Units.swift
//  CGMate
//
//  Glucose (mg/dL, mmol/L), weight (lb, kg, st & lb) and height (ft/in, cm) units,
//  plus the optional personal profile. Everything is stored in mg/dL, kg and cm.
//

import SwiftUI
import Charts

enum GlucoseUnit: String, CaseIterable, Identifiable {
    case mgdl, mmol

    var id: String { rawValue }
    var title: String { self == .mmol ? "mmol/L" : "mg/dL" }

    static let key = "glucoseUnit"
    static let factor = 18.0182

    static var isMmol: Bool { UserDefaults.standard.string(forKey: key) == "mmol" }
    static var label: String { isMmol ? "mmol/L" : "mg/dL" }

    static func string(_ mgdl: Double) -> String {
        isMmol ? String(format: "%.1f", mgdl / factor) : String(Int(mgdl.rounded()))
    }

    static func string(_ mgdl: Int) -> String { string(Double(mgdl)) }

    static func signed(_ mgdl: Int) -> String {
        let text = string(abs(mgdl))
        return mgdl >= 0 ? "+\(text)" : "-\(text)"
    }

    static func toMgdl(_ displayed: Double) -> Int {
        Int((isMmol ? displayed * factor : displayed).rounded())
    }

    static var axisTicks: [Int] {
        if isMmol {
            return stride(from: 2, through: 24, by: 2).map { Int((Double($0) * factor).rounded()) }
        }
        return Array(stride(from: 50, through: 400, by: 50))
    }

    static func axisLabel(_ mgdl: Double) -> String {
        isMmol ? String(format: "%.0f", mgdl / factor) : String(Int(mgdl.rounded()))
    }
}

extension View {
    // Y axis for any glucose chart, in the unit you picked.
    func glucoseYAxis() -> some View {
        chartYAxis {
            AxisMarks(values: GlucoseUnit.axisTicks) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(GlucoseUnit.axisLabel(number))
                    } else if let number = value.as(Int.self) {
                        Text(GlucoseUnit.axisLabel(Double(number)))
                    }
                }
            }
        }
    }
}

enum WeightUnit: String, CaseIterable, Identifiable {
    case lb, kg, st

    var id: String { rawValue }
    static let key = "weightUnit"
    static let lbPerKg = 2.20462

    var title: String {
        switch self {
        case .lb: return "Pounds (lb)"
        case .kg: return "Kilograms (kg)"
        case .st: return "Stone and pounds (st, lb)"
        }
    }

    static var current: WeightUnit {
        WeightUnit(rawValue: UserDefaults.standard.string(forKey: key) ?? "lb") ?? .lb
    }

    static func string(kg: Double) -> String {
        switch current {
        case .kg:
            return String(format: "%.1f kg", kg)
        case .lb:
            return String(format: "%.1f lb", kg * lbPerKg)
        case .st:
            let totalPounds = (kg * lbPerKg * 10).rounded() / 10
            let stone = Int(totalPounds / 14)
            let pounds = totalPounds - Double(stone) * 14
            return String(format: "%d st %.1f lb", stone, pounds)
        }
    }

    static func chartValue(kg: Double) -> Double { current == .kg ? kg : kg * lbPerKg }
    static var chartLabel: String { current == .kg ? "kg" : "lb" }
}

enum HeightUnit: String, CaseIterable, Identifiable {
    case ftIn, cm

    var id: String { rawValue }
    static let key = "heightUnit"

    var title: String { self == .cm ? "Centimeters (cm)" : "Feet and inches (ft, in)" }

    static var current: HeightUnit {
        HeightUnit(rawValue: UserDefaults.standard.string(forKey: key) ?? "ftIn") ?? .ftIn
    }

    static func string(cm: Double) -> String {
        switch current {
        case .cm:
            return String(format: "%.0f cm", cm)
        case .ftIn:
            let totalInches = Int((cm / 2.54).rounded())
            return "\(totalInches / 12) ft \(totalInches % 12) in"
        }
    }
}

// MARK: Profile

@Observable
final class UserProfile {
    static let shared = UserProfile()

    var name: String = UserDefaults.standard.string(forKey: "profileName") ?? "" {
        didSet { UserDefaults.standard.set(name, forKey: "profileName") }
    }
    var birthYear: Int = UserDefaults.standard.integer(forKey: "profileBirthYear") {
        didSet { UserDefaults.standard.set(birthYear, forKey: "profileBirthYear") }
    }
    var weightKg: Double = UserDefaults.standard.double(forKey: "profileWeightKg") {
        didSet { UserDefaults.standard.set(weightKg, forKey: "profileWeightKg") }
    }
    var heightCm: Double = UserDefaults.standard.double(forKey: "profileHeightCm") {
        didSet { UserDefaults.standard.set(heightCm, forKey: "profileHeightCm") }
    }
    var diabetesType: String = UserDefaults.standard.string(forKey: "profileDiabetesType") ?? "" {
        didSet { UserDefaults.standard.set(diabetesType, forKey: "profileDiabetesType") }
    }
    var sex: String = UserDefaults.standard.string(forKey: "profileSex") ?? "" {
        didSet { UserDefaults.standard.set(sex, forKey: "profileSex") }
    }

    static let diabetesTypes: [(key: String, title: String)] = [
        ("", "Prefer not to say"), ("type1", "Type 1"), ("type2", "Type 2"),
        ("prediabetes", "Prediabetes"), ("gestational", "Gestational"), ("other", "Other"), ("none", "No diabetes")
    ]

    static let sexes: [(key: String, title: String)] = [
        ("", "Prefer not to say"), ("female", "Female"), ("male", "Male"), ("other", "Other")
    ]

    var age: Int? {
        birthYear > 1900 ? Calendar.current.component(.year, from: Date()) - birthYear : nil
    }

    var bmi: Double? {
        guard weightKg > 0, heightCm > 0 else { return nil }
        let meters = heightCm / 100
        return weightKg / (meters * meters)
    }

    // A short line for the AI. Only used with third-party AI after consent, and only if you allow it.
    static var aiSummary: String {
        guard AlertDefaults.bool("shareProfileWithAI", true) else { return "" }
        let profile = UserProfile.shared
        var parts: [String] = []
        if let age = profile.age { parts.append("age \(age)") }
        if profile.weightKg > 0 { parts.append(String(format: "weight %.0f kg", profile.weightKg)) }
        if profile.heightCm > 0 { parts.append(String(format: "height %.0f cm", profile.heightCm)) }
        if let type = diabetesTypes.first(where: { $0.key == profile.diabetesType }), !type.key.isEmpty, type.key != "none" {
            parts.append("diabetes: \(type.title)")
        }
        return parts.isEmpty ? "" : "About the user: " + parts.joined(separator: ", ") + "."
    }
}

enum AIContext {
    static var suffix: String {
        var parts: [String] = []
        if GlucoseUnit.isMmol {
            parts.append("The user reads glucose in mmol/L. Data you receive is in mg/dL, so convert it (divide by 18.0) and show mmol/L with one decimal.")
        }
        let profile = UserProfile.aiSummary
        if !profile.isEmpty { parts.append(profile) }
        return parts.isEmpty ? "" : "\n" + parts.joined(separator: " ")
    }
}

// MARK: Inputs

struct WeightInput: View {
    @Binding var kg: Double
    @AppStorage(WeightUnit.key) private var unit = "lb"
    @State private var first = ""
    @State private var second = ""

    private var current: WeightUnit { WeightUnit(rawValue: unit) ?? .lb }

    var body: some View {
        HStack(spacing: 6) {
            field(current == .st ? "st" : current.rawValue, $first)
            if current == .st { field("lb", $second) }
        }
        .onAppear(perform: load)
        .onChange(of: unit) { _, _ in load() }
        .onChange(of: first) { _, _ in commit() }
        .onChange(of: second) { _, _ in commit() }
    }

    private func field(_ suffix: String, _ text: Binding<String>) -> some View {
        HStack(spacing: 2) {
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 60)
            Text(suffix).foregroundStyle(.secondary)
        }
    }

    private func load() {
        guard kg > 0 else { first = ""; second = ""; return }
        switch current {
        case .kg:
            first = String(format: "%.1f", kg)
        case .lb:
            first = String(format: "%.1f", kg * WeightUnit.lbPerKg)
        case .st:
            let totalPounds = (kg * WeightUnit.lbPerKg * 10).rounded() / 10
            let stone = Int(totalPounds / 14)
            first = String(stone)
            second = String(format: "%.1f", totalPounds - Double(stone) * 14)
        }
    }

    private func commit() {
        let a = Double(first) ?? 0
        let b = Double(second) ?? 0
        let newValue: Double
        switch current {
        case .kg: newValue = a
        case .lb: newValue = a / WeightUnit.lbPerKg
        case .st: newValue = (a * 14 + b) / WeightUnit.lbPerKg
        }
        if abs(newValue - kg) > 0.05 { kg = newValue }
    }
}

struct HeightInput: View {
    @Binding var cm: Double
    @AppStorage(HeightUnit.key) private var unit = "ftIn"
    @State private var first = ""
    @State private var second = ""

    private var current: HeightUnit { HeightUnit(rawValue: unit) ?? .ftIn }

    var body: some View {
        HStack(spacing: 6) {
            field(current == .cm ? "cm" : "ft", $first)
            if current == .ftIn { field("in", $second) }
        }
        .onAppear(perform: load)
        .onChange(of: unit) { _, _ in load() }
        .onChange(of: first) { _, _ in commit() }
        .onChange(of: second) { _, _ in commit() }
    }

    private func field(_ suffix: String, _ text: Binding<String>) -> some View {
        HStack(spacing: 2) {
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 50)
            Text(suffix).foregroundStyle(.secondary)
        }
    }

    private func load() {
        guard cm > 0 else { first = ""; second = ""; return }
        switch current {
        case .cm:
            first = String(format: "%.0f", cm)
        case .ftIn:
            let totalInches = Int((cm / 2.54).rounded())
            first = String(totalInches / 12)
            second = String(totalInches % 12)
        }
    }

    private func commit() {
        let a = Double(first) ?? 0
        let b = Double(second) ?? 0
        let newValue = current == .cm ? a : (a * 12 + b) * 2.54
        if abs(newValue - cm) > 0.6 { cm = newValue }
    }
}
