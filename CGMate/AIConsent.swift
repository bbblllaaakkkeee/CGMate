//
//  AIConsent.swift
//  CGMate
//
//  Third-party AI features only run after you agree to share data with the provider you chose.
//  Apple Intelligence runs on your iPhone and shares nothing.
//

import SwiftUI

enum AIConsent {
    static let key = "aiConsentGranted"

    static var granted: Bool { UserDefaults.standard.bool(forKey: key) }

    static func set(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
        if value {
            UserDefaults.standard.set(Date(), forKey: "aiConsentDate")
        } else {
            UserDefaults.standard.removeObject(forKey: "aiConsentDate")
        }
    }

    struct ConsentError: LocalizedError {
        var errorDescription: String? {
            "Third-party AI is turned off. Turn it on under Options, AI & Data Sharing, or switch to Apple Intelligence."
        }
    }

    static func requireThirdParty() throws {
        guard granted else { throw ConsentError() }
    }

    static let dataList: [String] = [
        "The messages you type or dictate in the chat",
        "Meal photos you ask it to analyze",
        "Glucose readings, carbs, insulin and pump settings that the assistant looks up to answer you",
        "Your age, weight, height and diabetes type, only if you add them and leave sharing on"
    ]

    static let providerLinks: [(name: String, url: String)] = [
        ("Google Gemini", "https://policies.google.com/privacy"),
        ("OpenAI", "https://openai.com/policies/privacy-policy"),
        ("Anthropic Claude", "https://www.anthropic.com/legal/privacy"),
        ("LogMeal", "https://logmeal.com")
    ]
}

// The explanation shown in setup and in settings.
struct AIDisclosureView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("What leaves your phone", systemImage: "paperplane").font(.headline)
            Text("If you turn on Google Gemini, OpenAI, Anthropic Claude or LogMeal, CGMate sends the following to the company you pick, using your own API key:")
                .font(.subheadline)
            ForEach(AIConsent.dataList, id: \.self) { item in
                Label(item, systemImage: "circle.fill")
                    .labelStyle(BulletLabelStyle())
                    .font(.subheadline)
            }
            Text("That company processes it under its own privacy policy. CGMate does not run any servers and never sees your data. Apple Intelligence runs on your iPhone and shares nothing.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                ForEach(AIConsent.providerLinks, id: \.name) { link in
                    if let url = URL(string: link.url) {
                        Link(link.name, destination: url).font(.caption)
                    }
                }
            }
        }
    }
}

struct BulletLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            configuration.icon.font(.system(size: 5)).foregroundStyle(.secondary)
            configuration.title
        }
    }
}
