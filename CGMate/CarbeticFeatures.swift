//
//  CarbeticFeatures.swift
//  CGMate
//
//  Carbetic-inspired features:
//  1. Local FPU & Absorption Time Badge (0 AI tokens)
//  2. Guided Multi-Angle Meal Scan (Top + 45 deg + Side, Eco-compressed)
//  3. Recipe URL / Text Per-Serving Carb & Macro Breakdown
//

import PhotosUI
import SwiftUI

enum CarbeticFeatureKeys {
    static let absorptionBadge = "plusShowAbsorptionBadge"
    static let multiAngleScan = "plusMultiAngleScan"
    static let recipeLookup = "plusRecipeLookup"
}

// MARK: - 1. FPU & Absorption Time Badge (Zero AI Tokens)

struct MealAbsorptionBadge: View {
    @AppStorage(CarbeticFeatureKeys.absorptionBadge) private var enabled = true
    let carbs: Double
    let fat: Double
    let protein: Double
    let fiber: Double

    private var fpu: Double {
        (fat * 9.0 + protein * 4.0) / 100.0
    }

    private var absorptionProfile: (label: String, color: Color) {
        if fat >= 20 || fpu >= 2.0 {
            return ("Slow (~4–5h)", .orange)
        } else if fat >= 10 || protein >= 20 || fiber >= 6 {
            return ("Medium (~3h)", .blue)
        } else {
            return ("Fast (~1.5–2h)", .green)
        }
    }

    var body: some View {
        if enabled && (carbs > 0 || fat > 0 || protein > 0) {
            let profile = absorptionProfile
            HStack(spacing: 8) {
                Label(profile.label, systemImage: "clock.arrow.2.circlepath")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(profile.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(profile.color.opacity(0.14), in: Capsule())

                if fpu >= 0.2 {
                    Text(String(format: "%.1f FPU", fpu))
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.14), in: Capsule())
                }
            }
        }
    }
}

// MARK: - 2. Guided Multi-Angle Meal Scan

struct MultiAngleMealScannerSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss

    let onStartChatWithPhotos: (_ prompt: String, _ firstImage: Data, _ extraImages: [Data]) -> Void

    @State private var angleImages: [UIImage?] = [nil, nil, nil]
    @State private var activeSlot: Int?
    @State private var showCameraForSlot: Int?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var note = ""

    private let anglePrompts: [(title: String, hint: String, icon: String)] = [
        ("1. Top-Down", "Directly above the plate", "arrow.down.circle"),
        ("2. 45° Angle", "Shows bowl/plate depth", "angle"),
        ("3. Side (90°)", "Shows stack height & thickness", "rectangle.split.2x1")
    ]

    private var capturedCount: Int {
        angleImages.compactMap { $0 }.count
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(0 ..< 3, id: \.self) { index in
                        let spec = anglePrompts[index]
                        HStack(spacing: 12) {
                            if let img = angleImages[index] {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            } else {
                                Image(systemName: spec.icon)
                                    .font(.title2)
                                    .foregroundStyle(appModel.selectedTheme.color)
                                    .frame(width: 56, height: 56)
                                    .background(appModel.selectedTheme.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(spec.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(spec.hint)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Menu {
                                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                    Button {
                                        showCameraForSlot = index
                                    } label: {
                                        Label("Take Photo", systemImage: "camera")
                                    }
                                }
                                Button {
                                    activeSlot = index
                                } label: {
                                    Label("Choose from Photos", systemImage: "photo")
                                }
                                if angleImages[index] != nil {
                                    Button("Remove", systemImage: "trash", role: .destructive) {
                                        angleImages[index] = nil
                                    }
                                }
                            } label: {
                                Text(angleImages[index] == nil ? "Add" : "Change")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(appModel.selectedTheme.color.opacity(0.16), in: Capsule())
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Capture 2–3 Angles for Volume Accuracy")
                } footer: {
                    Text("Photos are compressed with \(ImageCompressionMode.current.displayName) to minimize AI token usage.")
                }

                Section("Optional Note") {
                    TextField("e.g. brown rice, light dressing", text: $note)
                }

                Section {
                    Button {
                        submitAngles()
                    } label: {
                        Label(
                            capturedCount >= 2 ? "Analyze \(capturedCount) Angles" : "Analyze Photo",
                            systemImage: "sparkles"
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appModel.selectedTheme.color)
                    .disabled(capturedCount == 0)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
            }
            .navigationTitle("Multi-Angle Scan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: Binding(
                get: { showCameraForSlot != nil },
                set: { if !$0 { showCameraForSlot = nil } }
            )) {
                if let slot = showCameraForSlot {
                    CameraPicker { image in
                        angleImages[slot] = image
                        showCameraForSlot = nil
                    }
                }
            }
            .photosPicker(
                isPresented: Binding(
                    get: { activeSlot != nil },
                    set: { if !$0 { activeSlot = nil } }
                ),
                selection: $pickedPhoto,
                matching: .images
            )
            .onChange(of: pickedPhoto) { _, item in
                guard let item, let slot = activeSlot else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data)
                    {
                        angleImages[slot] = image
                    }
                    pickedPhoto = nil
                    activeSlot = nil
                }
            }
        }
    }

    private func submitAngles() {
        let compressed = angleImages.compactMap { $0 }.compactMap { ImageResizer.resizeForUpload($0) }
        guard let first = compressed.first else { return }
        let extra = Array(compressed.dropFirst())
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = """
        Estimate carbs, protein, fat, and fiber using these \(compressed.count) angle(s) of the same meal to judge plate volume and depth accurately.\(cleanNote.isEmpty ? "" : " Note: \(cleanNote)")
        """
        onStartChatWithPhotos(prompt, first, extra)
        dismiss()
    }
}

// MARK: - 3. Recipe URL / Text Breakdown

struct RecipeLookupSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss

    @State private var recipeInput = ""
    @State private var servings = 4
    @State private var isBusy = false
    @State private var errorText: String?
    @State private var estimatedMeal: EstimatedRecipeResult?

    struct EstimatedRecipeResult {
        let title: String
        let carbsPerServing: Double
        let fatPerServing: Double
        let proteinPerServing: Double
        let fiberPerServing: Double
        let summary: String
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Paste recipe URL or ingredients...", text: $recipeInput, axis: .vertical)
                        .lineLimit(2 ... 6)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Stepper("Servings in recipe: \(servings)", value: $servings, in: 1 ... 24)
                } header: {
                    Text("Recipe Link or Ingredients")
                } footer: {
                    Text("If you paste a URL, CGMate strips HTML locally so only the clean ingredient text is sent to AI (minimal tokens).")
                }

                Section {
                    Button {
                        Task { await analyzeRecipe() }
                    } label: {
                        HStack {
                            Spacer()
                            if isBusy {
                                ProgressView()
                            } else {
                                Label("Estimate Per-Serving Macros", systemImage: "sparkles")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(recipeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isBusy)
                }

                if let errorText {
                    Section {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                if let result = estimatedMeal {
                    Section("Per Serving (1/\(servings))") {
                        Text(result.title)
                            .font(.headline)
                        HStack {
                            Text("Carbs").foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(result.carbsPerServing.rounded())) g").bold()
                        }
                        HStack {
                            Text("Fat / Protein / Fiber").foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(result.fatPerServing.rounded()))F / \(Int(result.proteinPerServing.rounded()))P / \(Int(result.fiberPerServing.rounded()))Fib")
                                .font(.caption.monospacedDigit())
                        }
                        MealAbsorptionBadge(
                            carbs: result.carbsPerServing,
                            fat: result.fatPerServing,
                            protein: result.proteinPerServing,
                            fiber: result.fiberPerServing
                        )
                        if !result.summary.isEmpty {
                            Text(result.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button {
                            TrioHandoff.send(
                                carbs: result.carbsPerServing,
                                fat: result.fatPerServing,
                                protein: result.proteinPerServing,
                                mealName: result.title
                            )
                        } label: {
                            Label("Copy \(Int(result.carbsPerServing.rounded()))g & Open \(TrioHandoff.targetAppName)", systemImage: "arrow.up.forward.app")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.tint(appModel.selectedTheme.color).interactive(), in: .rect(cornerRadius: 12))
                    }
                }
            }
            .navigationTitle("Recipe Carb Lookup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func analyzeRecipe() async {
        let trimmed = recipeInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isBusy = true
        errorText = nil

        do {
            let contentText: String
            if let url = URL(string: trimmed), ["http", "https"].contains(url.scheme?.lowercased()) {
                contentText = try await fetchCleanRecipeText(from: url)
            } else {
                contentText = String(trimmed.prefix(3500))
            }

            let instructions = """
            You calculate per-serving nutrition for Type 1 diabetes carb counting.
            Respond ONLY with valid JSON: {"title": string, "carbs": number, "fat": number, "protein": number, "fiber": number, "summary": string}.
            All numbers must be grams PER SINGLE SERVING (total divided by \(servings)). Keep summary under 18 words.
            """
            let prompt = "Recipe (\(servings) servings):\n\(contentText)"
            let raw = try await appModel.respondUsingSelectedProvider(instructions: instructions, prompt: prompt)
            let parsed = try decodeRecipeJSON(from: raw)
            estimatedMeal = parsed
        } catch {
            errorText = "Couldn't analyze recipe: \(error.localizedDescription)"
        }
        isBusy = false
    }

    private func fetchCleanRecipeText(from url: URL) async throws -> String {
        let (data, _) = try await URLSession.shared.data(from: url)
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            throw URLError(.cannotDecodeContentData)
        }
        var cleaned = html
        cleaned = cleaned.replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: " ", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: " ", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return String(cleaned.trimmingCharacters(in: .whitespacesAndNewlines).prefix(3500))
    }

    private func decodeRecipeJSON(from raw: String) throws -> EstimatedRecipeResult {
        let cleaned = raw
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let start = cleaned.firstIndex(of: "{"),
              let end = cleaned.lastIndex(of: "}"),
              let data = String(cleaned[start ... end]).data(using: .utf8),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw URLError(.cannotParseResponse)
        }

        return EstimatedRecipeResult(
            title: (obj["title"] as? String) ?? "Recipe Serving",
            carbsPerServing: (obj["carbs"] as? Double) ?? Double(obj["carbs"] as? Int ?? 0),
            fatPerServing: (obj["fat"] as? Double) ?? Double(obj["fat"] as? Int ?? 0),
            proteinPerServing: (obj["protein"] as? Double) ?? Double(obj["protein"] as? Int ?? 0),
            fiberPerServing: (obj["fiber"] as? Double) ?? Double(obj["fiber"] as? Int ?? 0),
            summary: (obj["summary"] as? String) ?? ""
        )
    }
}
