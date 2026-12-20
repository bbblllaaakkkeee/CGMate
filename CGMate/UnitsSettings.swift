//
//  UnitsSettings.swift
//  CGMate
//
//  Units and profile, AI data sharing, and the about and setup screens.
//

import SwiftUI

enum Disclaimer {
    static let points: [(icon: String, text: String)] = [
        ("exclamationmark.triangle", "CGMate does not provide medical advice. Do not change your insulin, medications, diet or any other part of your health plan because of anything you see in this app. Always consult your doctor or care team first."),
        ("cross.case", "CGMate is not a medical device. It has not been cleared or approved by the FDA or any other regulator."),
        ("syringe", "It does not diagnose or treat anything, and it never tells you how much insulin to take."),
        ("waveform.path.ecg", "Readings come from your own CGM through Nightscout or Tidepool. They can be delayed, missing or wrong. Use your CGM, meter or pump for treatment decisions."),
        ("sparkles", "AI answers, meal photo estimates, carbs, macros and glucose responses are estimates and can be wrong."),
        ("bell.slash", "Alerts depend on your phone, notifications and internet connection and may not arrive. Do not use CGMate as your only alarm."),
        ("stethoscope", "Talk to your healthcare team before changing your care. In an emergency, call your local emergency number.")
    ]
}

struct DisclaimerView: View {
    var body: some View {
        List {
            ForEach(Disclaimer.points, id: \.text) { point in
                Label(point.text, systemImage: point.icon)
                    .font(.subheadline)
                    .padding(.vertical, 4)
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Important Information")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct UnitsProfileSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(GlucoseUnit.key) private var glucose = "mgdl"
    @AppStorage(WeightUnit.key) private var weight = "lb"
    @AppStorage(HeightUnit.key) private var height = "ftIn"
    @State private var profile = UserProfile.shared

    private var years: [Int] {
        let now = Calendar.current.component(.year, from: Date())
        return Array((1920...now).reversed())
    }

    var body: some View {
        @Bindable var profile = profile
        Form {
            Section {
                Picker("Glucose", selection: $glucose) {
                    ForEach(GlucoseUnit.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Weight", selection: $weight) {
                    ForEach(WeightUnit.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Height", selection: $height) {
                    ForEach(HeightUnit.allCases) { Text($0.title).tag($0.rawValue) }
                }
            } header: {
                Text("Units")
            } footer: {
                Text("mmol/L is the standard in the UK, Canada, Australia and much of Europe. Your target range, alerts and charts all follow this setting.")
            }

            Section {
                TextField("Name", text: $profile.name)
                Picker("Birth year", selection: $profile.birthYear) {
                    Text("Not set").tag(0)
                    ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                }
                HStack {
                    Text("Weight")
                    Spacer()
                    WeightInput(kg: $profile.weightKg)
                }
                HStack {
                    Text("Height")
                    Spacer()
                    HeightInput(cm: $profile.heightCm)
                }
                Picker("Diabetes", selection: $profile.diabetesType) {
                    ForEach(UserProfile.diabetesTypes, id: \.key) { Text($0.title).tag($0.key) }
                }
                Picker("Sex", selection: $profile.sex) {
                    ForEach(UserProfile.sexes, id: \.key) { Text($0.title).tag($0.key) }
                }
                if let bmi = profile.bmi {
                    LabeledContent("BMI", value: String(format: "%.1f", bmi))
                }
            } header: {
                Text("About you")
            } footer: {
                Text("Optional. This stays on your iPhone. It is only sent to a third-party AI if you turned that on and left profile sharing on under AI & Data Sharing.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Units & Profile")
        .onChange(of: glucose) { _, _ in
            Task { await appModel.loadData() }
        }
        .onDisappear { Task { await appModel.loadData() } }
    }
}

struct AISharingSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("shareProfileWithAI") private var shareProfile = true
    @State private var consent = AIConsent.granted

    var body: some View {
        Form {
            Section {
                Toggle("Allow third-party AI", isOn: $consent)
                    .onChange(of: consent) { _, value in AIConsent.set(value) }
                LabeledContent("AI provider", value: appModel.selectedProvider.label)
            } footer: {
                Text("Off by default. When off, only Apple Intelligence on your iPhone can answer. You pick the provider under AI Provider.")
            }

            Section { AIDisclosureView() }

            Section {
                Toggle("Include my profile", isOn: $shareProfile)
            } footer: {
                Text("Adds your age, weight, height and diabetes type to what the AI sees, so answers fit you better.")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("AI & Data Sharing")
    }
}

struct AboutSettingsView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("onboardingComplete") private var onboardingComplete = false
    @State private var demo = DemoMode.enabled

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        Form {
            AppInfoSection()

            Section {
                NavigationLink { DisclaimerView() } label: { Label("Important Information", systemImage: "exclamationmark.shield") }
                NavigationLink { PrivacyDataView() } label: { Label("Privacy & Data", systemImage: "hand.raised") }
                NavigationLink { ThirdPartyServicesView() } label: { Label("Third-Party Services", systemImage: "network") }
            }

            Section {
                Toggle("Demo mode", isOn: $demo)
                    .onChange(of: demo) { _, value in
                        DemoMode.set(value)
                        Task { await appModel.loadData() }
                    }
            } footer: {
                Text("Fills the app with sample glucose and meals. Nothing is sent or saved to your real data source.")
            }

            Section {
                Button { onboardingComplete = false } label: { Label("Run Setup Again", systemImage: "arrow.counterclockwise") }
            }

            VersionDetailsSection()
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("About")
    }
}

struct AddWeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (Double) -> Void
    @State private var kg = UserProfile.shared.weightKg

    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    Text("Weight")
                    Spacer()
                    WeightInput(kg: $kg)
                }
            }
            .navigationTitle("Add Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        UserProfile.shared.weightKg = kg
                        onSave(kg)
                        dismiss()
                    }
                    .disabled(kg <= 0)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
