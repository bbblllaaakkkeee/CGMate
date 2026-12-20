//
//  ProviderSettings.swift
//  CGMate
//
//  Created by Blake K on 8/2/26.
//


import SwiftUI

struct ProviderSettingsView: View {
    @Environment(AppModel.self) private var appModel
    
    var body: some View {
        List {
            Section {
                ForEach(AIProviderType.allCases) { provider in
                    Button {
                        appModel.aiProviderIndex = provider.rawValue
                    } label: {
                        HStack {
                            Image(systemName: provider.icon)
                                .frame(width: 24)
                            Text(provider.label)
                                .foregroundStyle(.primary)
                            Spacer()
                            if appModel.aiProviderIndex == provider.rawValue {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(appModel.selectedTheme.color)
                            }
                        }
                    }
                }
            } header: {
                Text("Choose Provider")
            } footer: {
                Text("Apple Intelligence runs on-device and works offline. Other providers require internet and an API key. This choice applies to chat, coach and weekly insights. Summaries always use Apple Intelligence.")
            }
            
            if let selected = AIProviderType(rawValue: appModel.aiProviderIndex), selected.needsAPIKey {
                Section {
                    SecureField("API Key", text: apiKeyBinding(for: selected))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("\(selected.label) API Key")
                } footer: {
                    Text(apiKeyHelpText(for: selected))
                }
            }
            
            Section {
                Picker("Photo Analysis Method", selection: Binding(
                    get: { appModel.mealPhotoSourceIndex },
                    set: { appModel.mealPhotoSourceIndex = $0 }
                )) {
                    ForEach(MealPhotoSource.allCases) { source in
                        Text(source.label).tag(source.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                
                if appModel.selectedMealPhotoSource == .usdaRefined {
                    SecureField("USDA API Key (optional)", text: Binding(
                        get: { appModel.usdaAPIKey },
                        set: { appModel.usdaAPIKey = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                } else if appModel.selectedMealPhotoSource == .logMeal {
                    SecureField("LogMeal API Token", text: Binding(
                        get: { appModel.logMealAPIKey },
                        set: { appModel.logMealAPIKey = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                }
            } header: {
                Text("Meal Photo Analysis")
            } footer: {
                switch appModel.selectedMealPhotoSource {
                case .usdaRefined:
                    Text("Your AI provider identifies the food, then USDA's database refines the carb, protein, and fat estimate. Leaving the key blank uses a shared demo key with lower rate limits. Get a free key at fdc.nal.usda.gov/api-key-signup.")
                case .aiOnly:
                    Text("Skips USDA entirely and trusts your selected AI provider's own nutrition estimate. Simpler, but usually less precise than a database lookup.")
                case .logMeal:
                    Text("Uses LogMeal's dedicated food AI to recognize the dish and pull nutrition data directly, completely independent of your AI provider selection above. Sign up free at logmeal.es and copy your APIUser token from the dashboard.")
                }
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("AI Provider")
    }
    
    func apiKeyBinding(for provider: AIProviderType) -> Binding<String> {
        switch provider {
        case .gemini:
            return Binding(get: { appModel.geminiAPIKey }, set: { appModel.geminiAPIKey = $0 })
        case .openAI:
            return Binding(get: { appModel.openAIAPIKey }, set: { appModel.openAIAPIKey = $0 })
        case .anthropic:
            return Binding(get: { appModel.anthropicAPIKey }, set: { appModel.anthropicAPIKey = $0 })
        case .appleIntelligence:
            return Binding(get: { "" }, set: { _ in })
        }
    }
    
    func apiKeyHelpText(for provider: AIProviderType) -> String {
        switch provider {
        case .gemini: return "Get a key at aistudio.google.com"
        case .openAI: return "Get a key at platform.openai.com"
        case .anthropic: return "Get a key at console.anthropic.com"
        case .appleIntelligence: return ""
        }
    }
}
