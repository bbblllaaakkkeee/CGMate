//
//  OnboardingView.swift
//  CGMate
//
//  First-launch setup: welcome, important information, units and profile, data source,
//  AI choices and consent, then notifications.
//

import SwiftUI
import UserNotifications

struct OnboardingModifier: ViewModifier {
    @AppStorage("onboardingComplete") private var complete = false

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: Binding(get: { !complete }, set: { _ in })) {
            OnboardingView()
        }
    }
}

extension View {
    func onboarding() -> some View { modifier(OnboardingModifier()) }
}

struct OnboardingView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("onboardingComplete") private var complete = false
    @AppStorage(GlucoseUnit.key) private var glucose = "mgdl"
    @AppStorage(WeightUnit.key) private var weight = "lb"
    @AppStorage(HeightUnit.key) private var height = "ftIn"
    @State private var profile = UserProfile.shared

    @State private var step = 0
    @State private var acknowledged = false
    @State private var sourceChoice = 0
    @State private var connecting = false
    @State private var connectMessage: String?
    @State private var aiChoice = 0
    @State private var agreed = false
    @State private var notificationsAsked = false

    private let lastStep = 5

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step), total: Double(lastStep))
                .padding(.horizontal, 24)
                .padding(.top, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch step {
                    case 0: welcome
                    case 1: important
                    case 2: aboutYou
                    case 3: dataSource
                    case 4: aiPage
                    default: finish
                    }
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)

            footer
        }
        .interactiveDismissDisabled()
        .onAppear {
            sourceChoice = DemoMode.enabled ? 2 : min(appModel.dataSourceIndex, 1)
            aiChoice = AIConsent.granted && appModel.selectedProvider != .appleIntelligence ? 1 : 0
            agreed = AIConsent.granted
        }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 54))
                .foregroundStyle(.tint)
            Text("Welcome to CGMate").font(.largeTitle.bold())
            Text("See your CGM data, understand how meals move your glucose, and ask an assistant about your numbers.")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Label("Live glucose, charts and time in range", systemImage: "chart.xyaxis.line")
                Label("Meal photos with your glucose response", systemImage: "camera.viewfinder")
                Label("Apple Watch app and complication", systemImage: "applewatch")
                Label("Fully customizable colors, charts and units", systemImage: "slider.horizontal.3")
            }
            .font(.subheadline)

            Button {
                DemoMode.set(true)
                sourceChoice = 2
                step = 1
            } label: {
                Label("Explore with demo data", systemImage: "play.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .padding(.top, 8)
            Text("No account needed. You can connect your own data later.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var important: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Important information").font(.title.bold())
            Text("CGMate is not medical advice. Please consult your doctor, and do not make any changes to your health plan based on this app.")
                .font(.headline)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
            ForEach(Disclaimer.points, id: \.text) { point in
                Label(point.text, systemImage: point.icon).font(.subheadline)
            }
            Toggle("I understand that CGMate is not medical advice and I will consult my doctor before changing my health plan", isOn: $acknowledged)
                .font(.headline)
                .padding(.top, 8)
        }
    }

    private var aboutYou: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Units and you").font(.title.bold())
            Text("Pick the units you use. You can change these any time in Options.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            GroupBox {
                VStack(spacing: 10) {
                    Picker("Glucose", selection: $glucose) {
                        ForEach(GlucoseUnit.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Weight", selection: $weight) {
                        ForEach(WeightUnit.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Picker("Height", selection: $height) {
                        ForEach(HeightUnit.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                }
            }

            Text("About you (optional)").font(.headline).padding(.top, 6)
            GroupBox {
                VStack(spacing: 10) {
                    TextField("First name", text: Bindable(profile).name)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Text("Weight")
                        Spacer()
                        WeightInput(kg: Bindable(profile).weightKg)
                    }
                    HStack {
                        Text("Height")
                        Spacer()
                        HeightInput(cm: Bindable(profile).heightCm)
                    }
                    Picker("Diabetes", selection: Bindable(profile).diabetesType) {
                        ForEach(UserProfile.diabetesTypes, id: \.key) { Text($0.title).tag($0.key) }
                    }
                }
            }
            Text("This stays on your iPhone. It is only shared with a third-party AI if you agree to that on a later screen.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func bind(_ keyPath: ReferenceWritableKeyPath<AppModel, String>) -> Binding<String> {
        Binding(get: { appModel[keyPath: keyPath] }, set: { appModel[keyPath: keyPath] = $0 })
    }

    private var dataSource: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Connect your data").font(.title.bold())
            Picker("Source", selection: $sourceChoice) {
                Text("Nightscout").tag(0)
                Text("Tidepool").tag(1)
                Text("Demo").tag(2)
            }
            .pickerStyle(.segmented)

            switch sourceChoice {
            case 0:
                Text("Enter your Nightscout site address and API secret. CGMate only reads your data and adds meals you log.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField("https://your-site.example.com", text: bind(\.nightscoutURL))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .textFieldStyle(.roundedBorder)
                SecureField("API secret", text: bind(\.nightscoutSecret))
                    .textFieldStyle(.roundedBorder)
            case 1:
                Text("Sign in with your Tidepool account. Your password is stored in the iOS Keychain.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField("Email", text: bind(\.tidepoolEmail))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    .textFieldStyle(.roundedBorder)
                SecureField("Password", text: bind(\.tidepoolPassword))
                    .textFieldStyle(.roundedBorder)
            default:
                Text("Demo mode shows two weeks of realistic sample glucose and meals so you can try everything. Nothing is sent anywhere.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button {
                Task { await connect() }
            } label: {
                HStack {
                    if connecting { ProgressView() }
                    Text(sourceChoice == 2 ? "Load demo data" : "Connect")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(connecting)

            if let connectMessage {
                Text(connectMessage).font(.footnote).foregroundStyle(.secondary)
            }
            Text("You can skip this and connect later under Options, Data Source.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var aiPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("AI features").font(.title.bold())
            Picker("AI", selection: $aiChoice) {
                Text("On this iPhone").tag(0)
                Text("Third-party AI").tag(1)
            }
            .pickerStyle(.segmented)

            if aiChoice == 0 {
                Text("Apple Intelligence answers questions on your iPhone. Nothing is sent to an outside company. It cannot analyze meal photos.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                AIDisclosureView()

                Picker("Provider", selection: Binding(
                    get: { appModel.aiProviderIndex == 0 ? 1 : appModel.aiProviderIndex },
                    set: { appModel.aiProviderIndex = $0 }
                )) {
                    ForEach(AIProviderType.allCases.filter { $0 != .appleIntelligence }) { Text($0.label).tag($0.rawValue) }
                }

                switch appModel.selectedProvider {
                case .gemini: SecureField("Gemini API key", text: bind(\.geminiAPIKey)).textFieldStyle(.roundedBorder)
                case .openAI: SecureField("OpenAI API key", text: bind(\.openAIAPIKey)).textFieldStyle(.roundedBorder)
                case .anthropic: SecureField("Anthropic API key", text: bind(\.anthropicAPIKey)).textFieldStyle(.roundedBorder)
                case .appleIntelligence: EmptyView()
                }
                Text("Your key is stored in the iOS Keychain. Meal photo analysis can use any of these providers.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle(isOn: $agreed) {
                    Text("I agree to send this information to \(appModel.selectedProvider.label) when I use AI features.")
                        .font(.subheadline.weight(.semibold))
                }
            }
            Text("You can change this any time under Options, AI & Data Sharing.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var finish: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54))
                .foregroundStyle(.green)
            Text("You're all set").font(.largeTitle.bold())
            Text("Turn on notifications to get low and high glucose alerts. You can fine-tune them in Options.")
                .foregroundStyle(.secondary)
            Button {
                Task {
                    _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                    notificationsAsked = true
                }
            } label: {
                Label(notificationsAsked ? "Notifications requested" : "Enable notifications", systemImage: "bell.badge")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(notificationsAsked)
            Text("Everything about the app, including colors, charts, units, the Apple Watch and AI, is in Options.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Footer

    private var canContinue: Bool {
        switch step {
        case 1: return acknowledged
        case 4: return aiChoice == 0 || agreed
        default: return true
        }
    }

    private var footer: some View {
        HStack {
            if step > 0 {
                Button("Back") { step -= 1 }
            }
            Spacer()
            if step == 0 {
                Button("Get Started") { step = 1 }
                    .buttonStyle(.borderedProminent)
            } else {
                Button(step == lastStep ? "Start CGMate" : "Continue") { advance() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canContinue)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(.bar)
    }

    private func advance() {
        if step == 3 { applyDataChoice() }
        if step == 4 { applyAIChoice() }
        if step == lastStep {
            complete = true
            Task { await appModel.loadData() }
        } else {
            step += 1
        }
    }

    private func applyDataChoice() {
        DemoMode.set(sourceChoice == 2)
        if sourceChoice != 2 { appModel.dataSourceIndex = sourceChoice }
    }

    private func applyAIChoice() {
        if aiChoice == 0 {
            appModel.aiProviderIndex = AIProviderType.appleIntelligence.rawValue
            AIConsent.set(false)
        } else {
            if appModel.aiProviderIndex == 0 { appModel.aiProviderIndex = AIProviderType.gemini.rawValue }
            AIConsent.set(agreed)
        }
    }

    private func connect() async {
        connecting = true
        connectMessage = nil
        applyDataChoice()
        await appModel.loadData()
        connectMessage = appModel.nightscoutStatusMessage
        connecting = false
    }
}
