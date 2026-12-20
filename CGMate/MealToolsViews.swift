//
//  MealToolsViews.swift
//  CGMate
//
//  Views for the meal photo extras: portion adjuster, past-meal hints, quick notes,
//  food and recipe lookup, the food report, and the settings screen.
//

import SwiftUI
import PhotosUI

// MARK: Inside the meal card

struct MealExtras: View {
    @Environment(AppModel.self) private var appModel
    let message: ChatMessage
    @Binding var items: [MealItem]

    @State private var factor = 1.0
    @State private var rows: [MealRow] = []
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var showCamera = false
    @State private var busy = false
    @State private var note: String?

    private var isMenu: Bool { message.text == MealMenu.marker }
    private var totalCarbs: Double { items.reduce(0) { $0 + $1.carbs } }
    private var totalProtein: Double { items.reduce(0) { $0 + $1.protein } }
    private var totalFiber: Double { items.reduce(0) { $0 + $1.fiber } }

    var body: some View {
        if MealPrefs.master {
            VStack(alignment: .leading, spacing: 8) {
                if isMenu {
                    Text("This is a menu. Tap the pencil, delete the dishes you did not order, then log.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if MealPrefs.showNet, totalFiber > 0 {
                    Text(MealPrefs.logNet
                         ? "Net carbs \(Int(max(0, totalCarbs - totalFiber).rounded())) g (this is what will be logged)"
                         : "Net carbs \(Int(max(0, totalCarbs - totalFiber).rounded())) g (carbs minus fiber)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if MealPrefs.history, !isMenu { historyBlock }
                if MealPrefs.pairing, !isMenu, let p = MealInsights.pairing(rows: rows, protein: totalProtein, fiber: totalFiber) {
                    Label("In your history, meals with \(p.label) rose about \(GlucoseUnit.string(p.gain)) \(GlucoseUnit.label) less per 30 g carbs (\(p.withCount) meals vs \(p.withoutCount)).", systemImage: "lightbulb")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if (MealPrefs.scaler || MealPrefs.leftover) && !isMenu { adjustBlock }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .task {
                guard MealPrefs.history || MealPrefs.pairing else { return }
                rows = MealInsights.rows(appModel: appModel, days: 90)
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    let data = ImageResizer.resizeForUpload(image)
                    Task { await subtractLeftovers(data) }
                }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        await subtractLeftovers(ImageResizer.resizeForUpload(image))
                    }
                    pickedPhoto = nil
                }
            }
        }
    }

    @ViewBuilder private var historyBlock: some View {
        let similar = MealInsights.similar(to: items, rows: rows, before: message.timestamp)
        if let last = similar.first, let impact = last.impact {
            VStack(alignment: .leading, spacing: 3) {
                Text("Last time you had something like this")
                    .font(.caption.weight(.semibold))
                Text("\(last.entry.date.formatted(.dateTime.weekday(.abbreviated).hour().minute())), \(Int(last.entry.carbs.rounded())) g carbs: peaked at \(GlucoseUnit.string(impact.peak)) \(GlucoseUnit.label), \(GlucoseUnit.signed(impact.rise)) in \(impact.minutesToPeak) min\(impact.stayedInRange ? ", stayed in range" : "").")
                    .font(.caption).foregroundStyle(.secondary)
                if similar.count >= 2 {
                    let rises = similar.compactMap { $0.impact?.rise }
                    let avg = Double(rises.reduce(0, +)) / Double(max(rises.count, 1))
                    Text("Across \(similar.count) similar meals the average rise was \(GlucoseUnit.signed(Int(avg.rounded()))).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var adjustBlock: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                if MealPrefs.scaler {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach([(0.25, "1/4"), (0.5, "1/2"), (0.75, "3/4"), (1.0, "1x"), (1.5, "1.5x"), (2.0, "2x")], id: \.0) { value, label in
                                Button(label) { apply(value) }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(abs(factor - value) < 0.01 ? appModel.selectedTheme.color.opacity(0.35) : Color.secondary.opacity(0.15), in: Capsule())
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    Text("Ate \(Int((factor * 100).rounded()))% of the estimate.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if MealPrefs.leftover {
                    Menu {
                        Button { showCamera = true } label: { Label("Take Photo of Leftovers", systemImage: "camera") }
                        PhotosPicker(selection: $pickedPhoto, matching: .images) {
                            Label("Choose Photo of Leftovers", systemImage: "photo")
                        }
                    } label: {
                        Label(busy ? "Reading leftovers..." : "Subtract Leftovers from a Photo", systemImage: "minus.circle")
                            .font(.caption.weight(.semibold))
                    }
                    .disabled(busy)
                }
                if let note {
                    Text(note).font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 4)
        } label: {
            Text("Adjust portion").font(.subheadline.weight(.semibold))
        }
    }

    private func scaled(_ item: MealItem, _ k: Double) -> MealItem {
        var c = item
        c.portionGrams *= k
        c.carbs *= k
        c.protein *= k
        c.fat *= k
        c.fiber *= k
        return c
    }

    private func apply(_ target: Double) {
        let rel = target / factor
        items = items.map { scaled($0, rel) }
        factor = target
    }

    private func subtractLeftovers(_ data: Data?) async {
        guard let data else { return }
        busy = true
        note = nil
        defer { busy = false }
        do {
            let left = try await appModel.analyzeLeftovers(imageData: data)
            let leftCarbs = left.reduce(0) { $0 + $1.carbs }
            let total = totalCarbs
            guard total > 0 else { return }
            let rel = max(0.02, (total - leftCarbs) / total)
            items = items.map { scaled($0, rel) }
            factor *= rel
            note = "Subtracted about \(Int(leftCarbs.rounded())) g carbs of leftovers."
        } catch {
            note = "Couldn't read the leftovers: \(error.localizedDescription)"
        }
    }
}

// MARK: Chat input helpers

struct QuickNoteChips: View {
    @Binding var text: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(MealPrefs.quickNoteList, id: \.self) { note in
                    Button(note) {
                        text = text.trimmingCharacters(in: .whitespaces).isEmpty ? note : text + ", " + note
                    }
                    .font(.caption)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.secondary.opacity(0.18), in: Capsule())
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
    }
}

struct MealLookupSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var kind: MealLookupKind = .restaurant
    @State private var query = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(MealLookupKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField(kind == .recipe ? "Paste a recipe link" : "Chipotle chicken bowl with rice and beans", text: $query, axis: .vertical)
                        .lineLimit(2...5)
                        .textInputAutocapitalization(kind == .recipe ? .never : .sentences)
                        .autocorrectionDisabled(kind == .recipe)
                } footer: {
                    Text(kind == .recipe
                         ? "The page text is read and sent to your AI provider to work out carbs per serving."
                         : "Name the restaurant and dish. Published nutrition is used when the AI knows it, otherwise it is an estimate. Always check the numbers.")
                }
            }
            .navigationTitle("Look Up Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Look Up") {
                        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
                        let k = kind
                        dismiss()
                        Task { await appModel.sendMealLookup(kind: k, query: q) }
                    }
                    .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: Statistics: food report

struct FoodReportSection: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage("foodReportDays") private var days = 14
    @AppStorage("foodReportFrequent") private var showFrequent = true
    @AppStorage("foodReportSpikes") private var showSpikes = true
    @AppStorage("foodReportGentle") private var showGentle = true

    var body: some View {
        if MealPrefs.foodReport {
            let rows = MealInsights.rows(appModel: appModel, days: days)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Food Report").font(.headline)
                    Spacer()
                    Picker("Period", selection: $days) {
                        Text("7 days").tag(7)
                        Text("14 days").tag(14)
                        Text("30 days").tag(30)
                    }
                    .pickerStyle(.menu)
                }
                if rows.isEmpty {
                    Text("No logged meals in this period yet. Meals you log from the chat show up here.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    summary(rows)
                    if showFrequent { frequent(rows) }
                    if showSpikes { spikes(rows) }
                    if showGentle { gentle(rows) }
                }
            }
            .padding(12)
            .glassEffect(.regular, in: .rect(cornerRadius: 14))
        }
    }

    private func summary(_ rows: [MealRow]) -> some View {
        let n = Double(rows.count)
        let carbs = rows.reduce(0) { $0 + $1.entry.carbs }
        let protein = rows.reduce(0) { $0 + $1.entry.protein }
        return HStack {
            stat("Meals", "\(rows.count)")
            Spacer()
            stat("Carbs / meal", "\(Int((carbs / n).rounded())) g")
            Spacer()
            stat("Protein / meal", "\(Int((protein / n).rounded())) g")
            Spacer()
            stat("Carbs / day", "\(Int((carbs / Double(days)).rounded())) g")
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.subheadline.weight(.semibold))
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func title(_ row: MealRow) -> String {
        let first = row.entry.name.split(separator: ",").first.map(String.init) ?? row.entry.name
        return first.trimmingCharacters(in: .whitespaces).capitalized
    }

    private func block<Content: View>(_ heading: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(heading).font(.caption.weight(.semibold))
            content()
        }
    }

    private func frequent(_ rows: [MealRow]) -> some View {
        let groups = Dictionary(grouping: rows, by: { title($0).lowercased() })
        let top = groups.values.sorted { $0.count > $1.count }.prefix(3).filter { $0.count >= 2 }
        return Group {
            if !top.isEmpty {
                block("Most frequent") {
                    ForEach(Array(top), id: \.first!.id) { g in
                        let avg = g.reduce(0) { $0 + $1.entry.carbs } / Double(g.count)
                        Text("\(title(g[0])): \(g.count) times, about \(Int(avg.rounded())) g carbs")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func spikes(_ rows: [MealRow]) -> some View {
        let top = rows.filter { $0.impact != nil && $0.entry.carbs >= 10 }
            .sorted { ($0.impact?.rise ?? 0) > ($1.impact?.rise ?? 0) }.prefix(3)
        return Group {
            if !top.isEmpty {
                block("Biggest spikes") {
                    ForEach(Array(top)) { r in
                        if let i = r.impact {
                            Text("\(title(r)): \(GlucoseUnit.signed(i.rise)), peak \(GlucoseUnit.string(i.peak)), \(Int(r.entry.carbs.rounded())) g")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func gentle(_ rows: [MealRow]) -> some View {
        let top = rows.filter { $0.normalizedRise != nil && $0.entry.carbs >= 20 }
            .sorted { ($0.normalizedRise ?? 0) < ($1.normalizedRise ?? 0) }.prefix(3)
        return Group {
            if !top.isEmpty {
                block("Gentlest on your glucose") {
                    ForEach(Array(top)) { r in
                        if let i = r.impact {
                            Text("\(title(r)): \(GlucoseUnit.signed(i.rise)) for \(Int(r.entry.carbs.rounded())) g")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

// MARK: Settings

struct MealToolsSettingsView: View {
    @AppStorage("mealToolsMaster") private var master = true
    @AppStorage("mealScaler") private var scaler = true
    @AppStorage("mealLeftoverPhoto") private var leftover = true
    @AppStorage("mealUseReferences") private var references = true
    @AppStorage("mealPromptHints") private var promptHints = true
    @AppStorage("mealPlateNote") private var plateNote = ""
    @AppStorage("mealLearn") private var learn = true
    @AppStorage("mealQuickNotes") private var quickNotes = true
    @AppStorage("mealQuickNoteList") private var quickNoteList = MealPrefs.defaultQuickNotes
    @AppStorage("mealFollowUp") private var followUp = true
    @AppStorage("mealFollowUpMinutes") private var followUpMinutes = 120
    @AppStorage("mealMenuScan") private var menuScan = true
    @AppStorage("mealLookup") private var lookup = true
    @AppStorage("mealBarcodeFallback") private var barcodeFallback = true
    @AppStorage("mealHistoryHint") private var history = true
    @AppStorage("mealPairing") private var pairing = true
    @AppStorage("mealShowNet") private var showNet = true
    @AppStorage("mealLogNet") private var logNet = false
    @AppStorage("statsShowFoodReport") private var foodReport = true
    @AppStorage("foodReportDays") private var reportDays = 14
    @AppStorage("foodReportFrequent") private var reportFrequent = true
    @AppStorage("foodReportSpikes") private var reportSpikes = true
    @AppStorage("foodReportGentle") private var reportGentle = true
    @State private var learnedCount = MealCorrections.all.count

    var body: some View {
        Form {
            Section {
                Toggle("Enable meal tools", isOn: $master)
            } footer: {
                Text("One switch for everything on this page. Turning it off leaves the basic photo, barcode and label scanning exactly as they were.")
            }

            if master {
                Section {
                    Toggle("Portion adjuster", isOn: $scaler)
                    Toggle("Subtract leftovers from a photo", isOn: $leftover)
                    Toggle("Use utensils and plates as size references", isOn: $references)
                    Toggle("Send my plate note with photos", isOn: $promptHints)
                    if promptHints {
                        TextField("Example: 9 inch dinner plates", text: $plateNote)
                    }
                    Toggle("Learn from my corrections", isOn: $learn)
                    if learn {
                        HStack {
                            Text("Foods learned")
                            Spacer()
                            Text("\(learnedCount)").foregroundStyle(.secondary)
                        }
                        Button("Forget what it learned", role: .destructive) {
                            MealCorrections.clear()
                            learnedCount = 0
                        }
                        .disabled(learnedCount == 0)
                    }
                } header: {
                    Text("Accuracy")
                } footer: {
                    Text("Learning stores per-100 g values for foods whose numbers you change, on this phone only, and mentions them to the AI on later photos.")
                }

                Section {
                    Toggle("Quick note chips on photos", isOn: $quickNotes)
                    if quickNotes {
                        TextEditor(text: $quickNoteList).frame(minHeight: 90)
                        Button("Reset chips") { quickNoteList = MealPrefs.defaultQuickNotes }
                    }
                    Toggle("Check-in reminder after logging", isOn: $followUp)
                    if followUp {
                        Picker("Remind me after", selection: $followUpMinutes) {
                            Text("30 minutes").tag(30)
                            Text("1 hour").tag(60)
                            Text("90 minutes").tag(90)
                            Text("2 hours").tag(120)
                            Text("3 hours").tag(180)
                        }
                    }
                    Toggle("Scan Menu in the chat menu", isOn: $menuScan)
                    Toggle("Look Up Food or Recipe in the chat menu", isOn: $lookup)
                    Toggle("Open label scan if a barcode is not found", isOn: $barcodeFallback)
                } header: {
                    Text("Faster logging")
                } footer: {
                    Text("Quick notes are one per line. Dictation still works for adding a spoken note to a photo.")
                }

                Section {
                    Toggle("Show what happened last time", isOn: $history)
                    Toggle("Pairing suggestions", isOn: $pairing)
                    Toggle("Show net carbs", isOn: $showNet)
                    Toggle("Log net carbs instead of total", isOn: $logNet)
                    Toggle("Food report on Statistics", isOn: $foodReport)
                    if foodReport {
                        Picker("Report period", selection: $reportDays) {
                            Text("7 days").tag(7)
                            Text("14 days").tag(14)
                            Text("30 days").tag(30)
                        }
                        Toggle("Most frequent meals", isOn: $reportFrequent)
                        Toggle("Biggest spikes", isOn: $reportSpikes)
                        Toggle("Gentlest meals", isOn: $reportGentle)
                    }
                } header: {
                    Text("Insights")
                } footer: {
                    Text("Insights use meals you logged and the glucose readings loaded on this phone. Net carbs subtracts fiber, so check with your care team before logging net carbs for insulin dosing.")
                }
            }
        }
        .navigationTitle("Meal Tools")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .onChange(of: followUp) { _, on in if !on { MealFollowUp.cancelAll() } }
    }
}
