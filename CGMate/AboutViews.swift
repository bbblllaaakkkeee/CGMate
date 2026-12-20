//
//  AboutViews.swift
//  CGMate
//
//  Settings > About: app info and version, the medical disclaimer, privacy details and every
//  third-party service CGMate can talk to, with a link to each one's privacy policy.
//

import SwiftUI
import UIKit

// MARK: - Service list

struct ThirdPartyService: Identifiable {
    let id: String
    let name: String
    let icon: String
    let purpose: String
    let sent: String
    let when: String
    let policy: String?
}

enum ThirdPartyServices {
    static let all: [ThirdPartyService] = [
        ThirdPartyService(
            id: "nightscout", name: "Nightscout (your own server)", icon: "server.rack",
            purpose: "Source of your glucose readings, treatments and profile.",
            sent: "Your server address and API secret. Meals or carbs you log are written to your server if you use those features.",
            when: "Whenever you choose Nightscout as your data source.",
            policy: "https://nightscout.github.io"
        ),
        ThirdPartyService(
            id: "tidepool", name: "Tidepool", icon: "cloud",
            purpose: "Alternative source of your glucose and insulin data.",
            sent: "Your Tidepool email and password to sign in. Your data is read from Tidepool.",
            when: "Whenever you choose Tidepool as your data source.",
            policy: "https://www.tidepool.org/privacy-policy"
        ),
        ThirdPartyService(
            id: "apple-intelligence", name: "Apple Intelligence", icon: "apple.intelligence",
            purpose: "Default AI for the coach, recaps, weekly insights and meal descriptions.",
            sent: "Runs on your iPhone. Nothing is sent to CGMate or to a third-party AI.",
            when: "Whenever Apple Intelligence is your AI provider.",
            policy: "https://www.apple.com/legal/privacy/"
        ),
        ThirdPartyService(
            id: "gemini", name: "Google Gemini", icon: "sparkles",
            purpose: "Optional cloud AI for the coach, recaps and meal photos.",
            sent: "Your questions, a summary of recent glucose, meals and logged events, and meal photos. Your profile too, if you leave that on.",
            when: "Only if you turn on Allow third-party AI and pick Gemini.",
            policy: "https://policies.google.com/privacy"
        ),
        ThirdPartyService(
            id: "openai", name: "OpenAI", icon: "sparkles",
            purpose: "Optional cloud AI for the coach, recaps and meal photos.",
            sent: "The same information as Gemini.",
            when: "Only if you turn on Allow third-party AI and pick OpenAI.",
            policy: "https://openai.com/policies/privacy-policy"
        ),
        ThirdPartyService(
            id: "anthropic", name: "Anthropic (Claude)", icon: "sparkles",
            purpose: "Optional cloud AI for the coach, recaps and meal photos.",
            sent: "The same information as Gemini.",
            when: "Only if you turn on Allow third-party AI and pick Anthropic.",
            policy: "https://www.anthropic.com/legal/privacy"
        ),
        ThirdPartyService(
            id: "logmeal", name: "LogMeal", icon: "camera.viewfinder",
            purpose: "Optional food recognition from meal photos.",
            sent: "The meal photo you choose to analyze.",
            when: "Only if you use LogMeal for meal photos.",
            policy: "https://logmeal.com"
        ),
        ThirdPartyService(
            id: "usda", name: "USDA FoodData Central", icon: "leaf",
            purpose: "Nutrition lookups for foods.",
            sent: "The food name you search for.",
            when: "When you search for a food and have added a USDA key.",
            policy: "https://www.usda.gov/privacy-policy"
        ),
        ThirdPartyService(
            id: "off", name: "Open Food Facts", icon: "barcode.viewfinder",
            purpose: "Barcode and packaged-food lookups.",
            sent: "The barcode you scan.",
            when: "When you scan a barcode.",
            policy: "https://world.openfoodfacts.org/privacy"
        ),
        ThirdPartyService(
            id: "health", name: "Apple Health", icon: "heart.fill",
            purpose: "Optional import of weight and step count.",
            sent: "Nothing leaves your iPhone. CGMate only reads, and never writes to Health.",
            when: "Only if you allow it in Apple Health settings.",
            policy: "https://www.apple.com/legal/privacy/"
        ),
        ThirdPartyService(
            id: "icloud", name: "iCloud", icon: "icloud",
            purpose: "Optional backup of appearance and layout preferences.",
            sent: "Colors, text size and which cards you show. No health information.",
            when: "Only if you turn on iCloud Sync.",
            policy: "https://www.apple.com/legal/privacy/"
        )
    ]
}

// MARK: - Third-party services

struct ThirdPartyServicesView: View {
    var body: some View {
        List {
            Section {
                Text("CGMate only talks to the services you set up. There are no ads, no analytics and no tracking. Tap a service to read its privacy policy.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(ThirdPartyServices.all) { service in
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(service.name, systemImage: service.icon)
                            .font(.headline)
                        Text(service.purpose).font(.subheadline)
                        detail("What it gets", service.sent)
                        detail("When", service.when)
                    }
                    .padding(.vertical, 4)
                    if let policy = service.policy, let url = URL(string: policy) {
                        Link(destination: url) {
                            Label("Privacy policy", systemImage: "arrow.up.right.square")
                        }
                    }
                }
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Third-Party Services")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detail(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(text).font(.footnote)
        }
    }
}

// MARK: - Privacy and data

struct PrivacyDataView: View {
    var body: some View {
        List {
            Section("Your data") {
                row("iphone", "Stays on your iPhone", "Your journal, meal library, photos, profile, chat history and settings are stored on this device. CGMate has no server and no account.")
                row("key", "Secrets in the Keychain", "API keys, your Nightscout secret and your Tidepool password are kept in the iOS Keychain.")
                row("icloud.slash", "Not in iCloud", "Health information is never stored in iCloud. Optional iCloud Sync backs up appearance and layout preferences only.")
                row("heart", "Apple Health", "CGMate can read weight and steps if you allow it. It never writes to Health.")
            }
            Section("Sharing") {
                row("hand.raised", "Only with your permission", "Nothing is sent to a third-party AI unless you turn on Allow third-party AI. Apple Intelligence runs on your iPhone.")
                row("nosign", "No ads or tracking", "CGMate has no ads, no analytics and no tracking, and it never sells or shares your data for marketing.")
            }
            Section("Your controls") {
                NavigationLink { AISharingSettingsView() } label: { Label("AI & Data Sharing", systemImage: "hand.raised") }
                NavigationLink { PrivacySettingsView() } label: { Label("Privacy & Security", systemImage: "lock.shield") }
                NavigationLink { ExportDataView() } label: { Label("Export Data", systemImage: "square.and.arrow.up.on.square") }
                NavigationLink { ThirdPartyServicesView() } label: { Label("Third-Party Services", systemImage: "network") }
            }
            Section {
                Text("To remove everything CGMate stores, delete the app. To remove data held by a service you connected, such as Nightscout, Tidepool or an AI provider, use that service's own account or privacy tools.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Deleting your data")
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Privacy & Data")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ icon: String, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon).font(.subheadline.weight(.semibold))
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - App info and version

struct AppInfoSection: View {
    @Environment(AppModel.self) private var appModel

    private var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }
    private var appName: String {
        (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? "CGMate"
    }
    private var short: String { info["CFBundleShortVersionString"] as? String ?? "1.0" }
    private var build: String { info["CFBundleVersion"] as? String ?? "1" }

    var body: some View {
        Section {
            HStack(spacing: 14) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 60, height: 60)
                    .background(appModel.selectedTheme.gradient, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(appName).font(.title3.bold())
                    Text("Version \(short) (\(build))").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            Text("Shows your CGM data from Nightscout or Tidepool, helps you see how meals affect your glucose, and lets you ask an assistant about your numbers. It is not a medical device.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

struct VersionDetailsSection: View {
    private var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }

    var body: some View {
        Section("Version") {
            LabeledContent("Version", value: info["CFBundleShortVersionString"] as? String ?? "1.0")
            LabeledContent("Build", value: info["CFBundleVersion"] as? String ?? "1")
            LabeledContent("iOS", value: UIDevice.current.systemVersion)
            LabeledContent("Device", value: UIDevice.current.model)
            LabeledContent("Copyright", value: "2026 Blake K")
        }
    }
}
