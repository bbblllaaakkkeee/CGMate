//
//  MealLibraryView.swift
//  CGMate
//
//  Favorites, foods and recipes with one-tap logging, meal scores, GI/GL and a pre-bolus timer.
//

import SwiftUI

struct MealLibraryView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var library = MealLibrary.shared
    @State private var kind: SavedMeal.Kind = .meal
    @State private var search = ""
    @State private var editing: SavedMeal?
    @State private var logging: SavedMeal?
    @State private var quickLogMessage: String?
    @AppStorage("netCarbs") private var netCarbs = false
    @AppStorage("showGI") private var showGI = true

    private var todayTreatments: [Treatment] {
        let start = Calendar.current.startOfDay(for: Date())
        return appModel.recentTreatments.filter { $0.date >= start }
    }

    var body: some View {
        let scores = library.scores(entries: appModel.recentEntries, treatments: appModel.recentTreatments)
        let list = library.sorted(kind, search: search)
        NavigationStack {
            List {
                todaySection
                Picker("Library", selection: $kind) {
                    ForEach(SavedMeal.Kind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                if list.isEmpty {
                    ContentUnavailableView(
                        search.isEmpty ? "Nothing saved yet" : "No matches",
                        systemImage: kind.icon,
                        description: Text(emptyHint)
                    )
                    .listRowSeparator(.hidden)
                }
                ForEach(list) { meal in
                    Button { logging = meal } label: { row(meal, score: scores[meal.id]) }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .leading) {
                            Button("Quick Log", systemImage: "bolt.fill") { quickLog(meal) }
                                .tint(appModel.selectedTheme.color)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Delete", systemImage: "trash", role: .destructive) { library.delete(meal.id) }
                            Button("Edit", systemImage: "pencil") { editing = meal }.tint(.orange)
                        }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $search, prompt: "Search \(kind.rawValue.lowercased())")
            .navigationTitle("Meals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editing = SavedMeal(name: "", kind: kind)
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $editing) { meal in
                MealEditorSheet(meal: meal) { library.upsert($0) }
            }
            .sheet(item: $logging) { meal in
                LogMealSheet(meal: meal)
            }
            .alert("Logged", isPresented: Binding(get: { quickLogMessage != nil }, set: { if !$0 { quickLogMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(quickLogMessage ?? "")
            }
        }
    }

    private var emptyHint: String {
        switch kind {
        case .meal: return "Meals you save from the chat, or add here, show up for one-tap logging."
        case .food: return "Add foods you eat often with their carbs per serving."
        case .recipe: return "Build a recipe from ingredients and CGMate works out carbs per serving."
        }
    }

    private var todaySection: some View {
        let carbs = todayTreatments.compactMap(\.carbs).reduce(0, +)
        let protein = todayTreatments.compactMap(\.protein).reduce(0, +)
        let fat = todayTreatments.compactMap(\.fat).reduce(0, +)
        return Section("Today") {
            HStack {
                stat("Carbs", carbs)
                stat("Protein", protein)
                stat("Fat", fat)
            }
        }
    }

    private func stat(_ label: String, _ value: Double) -> some View {
        VStack {
            Text("\(Int(value)) g").font(.title3.bold())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func row(_ meal: SavedMeal, score: MealScore?) -> some View {
        let shown = netCarbs ? meal.netCarbs : meal.carbs
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                HStack(spacing: 8) {
                    LibraryThumb(meal: meal)
                    Text(meal.name).font(.headline).lineLimit(2)
                }
                Spacer()
                Text("\(Int(shown.rounded())) g\(netCarbs ? " net" : "")").font(.headline)
            }
            HStack(spacing: 8) {
                Text(meal.servingLabel)
                if showGI, let gi = GlycemicIndex.lookup(meal.name) {
                    Text("GI \(gi) \(GlycemicIndex.giLabel(gi))")
                }
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if let score {
                Text(score.summary)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(score.averageRise > 60 ? Color.orange : Color.green)
            }
        }
        .contentShape(Rectangle())
    }

    private func quickLog(_ meal: SavedMeal) {
        Task {
            let carbs = netCarbs ? meal.netCarbs : meal.carbs
            do {
                try await appModel.logMeal(name: meal.name, carbs: carbs, protein: meal.protein, fat: meal.fat, fiber: meal.fiber, insulin: nil)
                library.markUsed(meal.id)
                quickLogMessage = "\(meal.name): \(Int(carbs.rounded())) g carbs"
            } catch {
                quickLogMessage = "Couldn't log: \(error.localizedDescription)"
            }
        }
    }
}

struct LogMealSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let meal: SavedMeal
    @State private var servings = 1.0
    @State private var insulinText = ""
    @State private var preBolus = false
    @State private var preBolusMinutes = 15
    @State private var isLogging = false
    @State private var errorText: String?
    @AppStorage("netCarbs") private var netCarbs = false
    @AppStorage("showGI") private var showGI = true
    @AppStorage("preBolusMinutes") private var defaultPreBolus = 15

    private let portions: [Double] = [0.5, 1, 1.5, 2]

    private var carbs: Double { (netCarbs ? meal.netCarbs : meal.carbs) * servings }
    private var canLog: Bool { !appModel.nightscoutURL.isEmpty && !isLogging }

    var body: some View {
        NavigationStack {
            Form {
                Section("Portion") {
                    Picker("Portion", selection: $servings) {
                        ForEach(portions, id: \.self) { Text("\(String(format: "%g", $0))x").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Stepper("\(String(format: "%g", servings)) x \(meal.servingLabel)", value: $servings, in: 0.25...10, step: 0.25)
                    Text("Hand guide: fist is about 1 cup, cupped hand about half a cup, palm about 3 oz of protein, thumb about 1 tablespoon.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Nutrition") {
                    nutritionRow("Carbs\(netCarbs ? " (net)" : "")", carbs)
                    nutritionRow("Protein", meal.protein * servings)
                    nutritionRow("Fat", meal.fat * servings)
                    nutritionRow("Fiber", meal.fiber * servings)
                    if showGI, let gi = GlycemicIndex.lookup(meal.name) {
                        let load = GlycemicIndex.load(gi: gi, carbs: meal.carbs * servings)
                        HStack {
                            Text("Glycemic index")
                            Spacer()
                            Text("~\(gi) (\(GlycemicIndex.giLabel(gi)))")
                        }
                        HStack {
                            Text("Glycemic load")
                            Spacer()
                            Text("~\(Int(load.rounded())) (\(GlycemicIndex.glLabel(load)))")
                        }
                    }
                }

                Section {
                    HStack {
                        Text("Insulin taken (optional)")
                        Spacer()
                        TextField("U", text: $insulinText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                    }
                    Toggle("Pre-bolus reminder", isOn: $preBolus)
                    if preBolus {
                        Stepper("Eat in \(preBolusMinutes) min", value: $preBolusMinutes, in: 5...45, step: 5)
                    }
                } footer: {
                    Text("Enter the insulin you actually gave on your pump. Logging records it in Nightscout. It does not deliver anything.")
                }

                Section {
                    Button {
                        TrioHandoff.send(
                            carbs: carbs,
                            fat: meal.fat * servings,
                            protein: meal.protein * servings,
                            mealName: meal.name
                        )
                    } label: {
                        Label("Copy \(Int(carbs.rounded()))g & Open \(TrioHandoff.targetAppName)", systemImage: "arrow.up.forward.app")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(appModel.selectedTheme.color).interactive(), in: .rect(cornerRadius: 14))
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                if let errorText {
                    Text(errorText).foregroundStyle(.red).font(.footnote)
                }
                if appModel.nightscoutURL.isEmpty {
                    Text("Logging needs a Nightscout connection.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(meal.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isLogging ? "Logging..." : "Log \(Int(carbs.rounded())) g") { log() }
                        .disabled(!canLog)
                }
            }
            .onAppear {
                preBolusMinutes = defaultPreBolus
            }
        }
    }

    private func nutritionRow(_ label: String, _ value: Double) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text("\(String(format: "%.0f", value)) g")
        }
    }

    private func log() {
        isLogging = true
        errorText = nil
        Task {
            do {
                try await appModel.logMeal(
                    name: meal.name,
                    carbs: carbs,
                    protein: meal.protein * servings,
                    fat: meal.fat * servings,
                    fiber: meal.fiber * servings,
                    insulin: Double(insulinText)
                )
                MealLibrary.shared.markUsed(meal.id)
                if preBolus { _ = await PreBolus.start(minutes: preBolusMinutes, meal: meal.name) }
                dismiss()
            } catch {
                errorText = "Couldn't log: \(error.localizedDescription)"
                isLogging = false
            }
        }
    }
}

struct MealEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SavedMeal
    let onSave: (SavedMeal) -> Void

    init(meal: SavedMeal, onSave: @escaping (SavedMeal) -> Void) {
        _draft = State(initialValue: meal)
        self.onSave = onSave
    }

    private var recipeTotals: (carbs: Double, protein: Double, fat: Double, fiber: Double) {
        let servings = max(draft.servingsPerRecipe, 1)
        return (
            draft.ingredients.reduce(0) { $0 + $1.carbs } / servings,
            draft.ingredients.reduce(0) { $0 + $1.protein } / servings,
            draft.ingredients.reduce(0) { $0 + $1.fat } / servings,
            draft.ingredients.reduce(0) { $0 + $1.fiber } / servings
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $draft.name)
                    Picker("Type", selection: $draft.kind) {
                        ForEach(SavedMeal.Kind.allCases) { Text($0.singular).tag($0) }
                    }
                    TextField("Serving, e.g. 1 cup", text: $draft.servingLabel)
                }

                if draft.kind == .recipe {
                    Section("Ingredients") {
                        ForEach($draft.ingredients) { $ingredient in
                            VStack(alignment: .leading, spacing: 6) {
                                TextField("Ingredient", text: $ingredient.name)
                                HStack {
                                    numberField("Carbs", $ingredient.carbs)
                                    numberField("Protein", $ingredient.protein)
                                    numberField("Fat", $ingredient.fat)
                                    numberField("Fiber", $ingredient.fiber)
                                }
                            }
                        }
                        .onDelete { draft.ingredients.remove(atOffsets: $0) }
                        Button("Add Ingredient", systemImage: "plus.circle") {
                            draft.ingredients.append(RecipeIngredient())
                        }
                    }
                    Section {
                        Stepper("Makes \(String(format: "%g", draft.servingsPerRecipe)) servings", value: $draft.servingsPerRecipe, in: 1...24, step: 1)
                        let totals = recipeTotals
                        Text("Per serving: \(Int(totals.carbs.rounded())) g carbs, \(Int(totals.protein.rounded())) g protein, \(Int(totals.fat.rounded())) g fat")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Per serving (grams)") {
                        labeledNumber("Carbs", $draft.carbs)
                        labeledNumber("Protein", $draft.protein)
                        labeledNumber("Fat", $draft.fat)
                        labeledNumber("Fiber", $draft.fiber)
                    }
                }
            }
            .navigationTitle(draft.name.isEmpty ? "New \(draft.kind.singular)" : draft.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var result = draft
                        result.name = result.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if result.kind == .recipe {
                            let totals = recipeTotals
                            result.carbs = totals.carbs
                            result.protein = totals.protein
                            result.fat = totals.fat
                            result.fiber = totals.fiber
                        }
                        onSave(result)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func labeledNumber(_ label: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
        }
    }

    private func numberField(_ label: String, _ value: Binding<Double>) -> some View {
        VStack(spacing: 2) {
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .textFieldStyle(.roundedBorder)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }
}
