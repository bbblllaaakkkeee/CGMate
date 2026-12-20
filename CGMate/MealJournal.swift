//
//  MealJournal.swift
//  CGMate
//
//  A photo diary of your meals. Each meal shows how your glucose responded over the next 3 hours,
//  with fiber, tags and notes, and a one-tap way to save a meal to your library.
//

import SwiftUI
import PhotosUI
import AppIntents

enum JournalTag {
    static let all = ["Exercise", "Sick day", "Restaurant", "Stress", "Late night", "Homemade", "Alcohol"]
}

struct JournalEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    var date: Date
    var name: String
    var carbs: Double
    var protein: Double
    var fat: Double
    var photoFile: String?
    var fiber: Double?
    var tags: [String]?
    var note: String?
    var modified: Date?

    var netCarbs: Double { max(0, carbs - (fiber ?? 0)) }
}

@Observable
final class MealJournal {
    static let shared = MealJournal()
    private let key = "mealJournalEntries"
    private(set) var entries: [JournalEntry] = []

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([JournalEntry].self, from: data) {
            entries = saved.sorted { $0.date > $1.date }
        }
    }

    var folder: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("MealPhotos")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func photoURL(_ file: String) -> URL {
        let local = folder.appendingPathComponent(file)
        if FileManager.default.fileExists(atPath: local.path) { return local }
        if let cloud = CloudSync.shared.photoFolder {
            let url = cloud.appendingPathComponent(file)
            if !FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
            return url
        }
        return local
    }

    func writeURL(_ file: String) -> URL {
        if CloudSync.shared.enabled, let cloud = CloudSync.shared.photoFolder {
            return cloud.appendingPathComponent(file)
        }
        return folder.appendingPathComponent(file)
    }

    private func persist() {
        MealSpotlight.reindex(entries)
        CloudSync.shared.schedulePush()
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func add(name: String, carbs: Double, protein: Double, fat: Double, fiber: Double = 0, photo: Data?, date: Date = Date()) {
        var entry = JournalEntry(date: date, name: name, carbs: carbs, protein: protein, fat: fat)
        entry.fiber = fiber > 0 ? fiber : nil
        entry.modified = Date()
        if let photo, let image = UIImage(data: photo), let jpeg = ImageResizer.resizeForUpload(image) {
            let file = entry.id.uuidString + ".jpg"
            try? jpeg.write(to: writeURL(file))
            entry.photoFile = file
        }
        entries.insert(entry, at: 0)
        entries.sort { $0.date > $1.date }
        persist()
    }

    func applySynced(_ merged: [JournalEntry]) {
        entries = merged.sorted { $0.date > $1.date }
        MealSpotlight.reindex(entries)
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: key) }
    }

    func update(_ entry: JournalEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        var updated = entry
        updated.modified = Date()
        entries[index] = updated
        persist()
    }

    func delete(_ entry: JournalEntry) {
        CloudSync.shared.recordDeletion(kind: "journal", id: entry.id)
        if let file = entry.photoFile { try? FileManager.default.removeItem(at: photoURL(file)) }
        entries.removeAll { $0.id == entry.id }
        persist()
    }

    func photo(for entry: JournalEntry) -> UIImage? {
        guard let file = entry.photoFile else { return nil }
        return UIImage(contentsOfFile: photoURL(file).path)
    }

    // Saves the meal, and a copy of its photo, to the Meal Library. Returns false if it is already there.
    @MainActor
    func saveToLibrary(_ entry: JournalEntry) -> Bool {
        let library = MealLibrary.shared
        if library.items.contains(where: { $0.kind == .meal && $0.name.caseInsensitiveCompare(entry.name) == .orderedSame }) {
            return false
        }
        var meal = SavedMeal(
            name: entry.name,
            kind: .meal,
            servingLabel: "1 meal",
            carbs: entry.carbs,
            protein: entry.protein,
            fat: entry.fat,
            fiber: entry.fiber ?? 0
        )
        if let file = entry.photoFile {
            let copy = "lib-" + meal.id.uuidString + ".jpg"
            if (try? FileManager.default.copyItem(at: photoURL(file), to: writeURL(copy))) != nil {
                meal.photoFile = copy
            }
        }
        library.upsert(meal)
        return true
    }

    // Sample meals for demo mode so the journal is not empty.
    func seedDemo(from treatments: [Treatment]) {
        guard entries.isEmpty else { return }
        let meals = treatments.filter { ($0.carbs ?? 0) >= 15 }.sorted { $0.date > $1.date }.prefix(8)
        for (index, meal) in meals.enumerated() {
            let name = meal.notes ?? "Meal"
            var entry = JournalEntry(date: meal.date, name: name, carbs: meal.carbs ?? 0, protein: meal.protein ?? 0, fat: meal.fat ?? 0)
            let seed = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
            entry.fiber = Double(seed % 9 + 2)
            if index % 4 == 1 { entry.tags = ["Restaurant"] }
            if index % 5 == 2 { entry.tags = ["Exercise"] }
            entries.append(entry)
        }
        persist()
    }
}

extension AppModel {
    func journalImpact(for entry: JournalEntry) -> MealImpact? {
        let meal = Treatment(carbs: max(entry.carbs, 5), insulin: nil, date: entry.date)
        let nearbyInsulin = recentTreatments.filter {
            ($0.insulin ?? 0) > 0 && abs($0.date.timeIntervalSince(entry.date)) <= 15 * 60
        }
        let results = MealImpact.compute(entries: recentEntries, treatments: [meal] + nearbyInsulin)
        return results.first { $0.id == meal.id }
    }
}

private func signedDouble(_ mgdl: Double) -> String {
    GlucoseUnit.isMmol ? String(format: "%+.1f", mgdl / GlucoseUnit.factor) : String(format: "%+.0f", mgdl)
}

// MARK: Journal screen

struct MealJournalView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var journal = MealJournal.shared
    @State private var showAdd = false
    @State private var editing: JournalEntry?
    @State private var filterTag: String?
    @State private var savedNotice: String?
    @State private var searchText = ""
    @State private var smartFilter: JournalSearchFilter?
    @State private var smartSearching = false
    @State private var searchMessage: String?
    var embedded = false

    private typealias Row = (entry: JournalEntry, impact: MealImpact?)

    private var rows: [Row] {
        journal.entries
            .filter { filterTag == nil || ($0.tags ?? []).contains(filterTag!) }
            .filter {
                searchText.isEmpty || smartFilter != nil
                    || $0.name.localizedCaseInsensitiveContains(searchText)
                    || ($0.note ?? "").localizedCaseInsensitiveContains(searchText)
            }
            .map { ($0, appModel.journalImpact(for: $0)) }
            .filter { smartFilter?.matches(entry: $0.0, impact: $0.1) ?? true }
    }

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack {
                content
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                    }
            }
        }
    }

    private var content: some View {
        let data = rows
        let measured = data.compactMap { $0.impact }
        return List {
            if smartSearching || smartFilter != nil || searchMessage != nil {
                Section {
                    if smartSearching {
                        HStack { ProgressView(); Text("Understanding your search...").foregroundStyle(.secondary) }
                    } else if let smartFilter {
                        HStack {
                            Label(smartFilter.summary, systemImage: "sparkles").font(.footnote)
                            Spacer()
                            Button("Clear") { self.smartFilter = nil; searchText = "" }.font(.footnote)
                        }
                    } else if let searchMessage {
                        Text(searchMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if PendingQueue.shared.items.count > 0 {
                Section { PendingUploadsNote() }
            }

            if measured.count >= 2 {
                Section { summary(measured, data) }
            }

            if let fiberLine = fiberInsight(data) {
                Section {
                    Label(fiberLine, systemImage: "leaf")
                        .font(.footnote)
                }
            }

            if let timeLine = JournalInsights.bestTime(data) {
                Section {
                    Label(timeLine, systemImage: "clock")
                        .font(.footnote)
                }
            }

            if data.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "fork.knife.circle").font(.largeTitle).foregroundStyle(.secondary)
                        Text(filterTag == nil ? "No meals yet" : "No meals with this tag").font(.headline)
                        Text("Add a photo of a meal, or log one from the AI chat or your Meal Library. CGMate will show how your glucose responded over the next 3 hours.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            }

            ForEach(data, id: \.entry.id) { row in
                JournalRow(entry: row.entry, impact: row.impact, photo: journal.photo(for: row.entry))
                    .contentShape(Rectangle())
                    .onTapGesture { editing = row.entry }
                    .contextMenu {
                        Button { logAgain(row.entry) } label: { Label("Log again", systemImage: "arrow.clockwise") }
                        Button {
                            savedNotice = journal.saveToLibrary(row.entry) ? "Saved to your Meal Library." : "Already in your Meal Library."
                        } label: { Label("Save to Library", systemImage: "star") }
                        Button { editing = row.entry } label: { Label("Edit tags and notes", systemImage: "tag") }
                        Button { AskCoach.aboutMeal(row.entry, impact: row.impact) } label: { Label("Ask coach about this", systemImage: "sparkles") }
                    }
                    .listRowSeparator(.hidden)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { journal.delete(row.entry) } label: { Label("Delete", systemImage: "trash") }
                    }
                    .swipeActions(edge: .leading) {
                        Button { logAgain(row.entry) } label: { Label("Log again", systemImage: "arrow.clockwise") }
                        .tint(.green)
                        Button {
                            savedNotice = journal.saveToLibrary(row.entry) ? "Saved to your Meal Library." : "Already in your Meal Library."
                        } label: { Label("Library", systemImage: "star") }
                        .tint(.yellow)
                    }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Meal Journal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                Menu {
                    Button("All meals") { filterTag = nil }
                    ForEach(JournalTag.all, id: \.self) { tag in
                        Button(tag) { filterTag = tag }
                    }
                } label: {
                    Image(systemName: filterTag == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showAdd = true } label: { Image(systemName: "camera.fill") }
            }
        }
        .searchable(text: $searchText, prompt: "Search, or ask: pasta over 180")
        .onSubmit(of: .search) { Task { await runSmartSearch() } }
        .onChange(of: searchText) { _, _ in
            smartFilter = nil
            searchMessage = nil
        }
        .sheet(isPresented: $showAdd) { AddJournalMealSheet() }
        .sheet(item: $editing) { entry in JournalEditSheet(entry: entry) }
        // Lets Siri know which meal is on screen, so "log this again" works.
        .userActivity("com.cgmate.journalMeal", isActive: editing != nil) { activity in
            if let meal = editing {
                activity.title = meal.name
                activity.appEntityIdentifier = EntityIdentifier(for: JournalMealEntity(meal))
            }
        }
        .alert("Meal Journal", isPresented: Binding(get: { savedNotice != nil }, set: { if !$0 { savedNotice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(savedNotice ?? "")
        }
    }

    // Press search to have Apple Intelligence read a question like "pasta dinners that spiked me".
    private func runSmartSearch() async {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.split(separator: " ").count >= 2 else { return }
        guard OnDeviceAI.available else { return }
        smartSearching = true
        defer { smartSearching = false }
        do {
            let filter = try await OnDeviceAI.interpretSearch(query)
            let useful = filter.nameContains?.isEmpty == false || filter.tag?.isEmpty == false
                || filter.minRise != nil || filter.maxRise != nil || filter.peakAbove != nil || filter.daysBack != nil
            if useful { smartFilter = filter } else { searchMessage = "I couldn't turn that into a filter, so I'm matching the words." }
        } catch {
            searchMessage = "Smart search isn't available right now."
        }
    }

    private func logAgain(_ entry: JournalEntry) {
        Task {
            do {
                try await appModel.logMeal(
                    name: entry.name, carbs: entry.carbs, protein: entry.protein, fat: entry.fat,
                    fiber: entry.fiber ?? 0, insulin: nil,
                    photo: journal.photo(for: entry)?.jpegData(compressionQuality: 0.8)
                )
                savedNotice = "Logged \(entry.name) again."
            } catch {
                savedNotice = "Could not log it: \(error.localizedDescription)"
            }
        }
    }

    private func fiberInsight(_ data: [Row]) -> String? {
        let measured = data.compactMap { row -> (fiber: Double, perTen: Double)? in
            guard let impact = row.impact, row.entry.carbs >= 15 else { return nil }
            return (row.entry.fiber ?? 0, Double(impact.rise) / row.entry.carbs * 10)
        }
        let high = measured.filter { $0.fiber >= 5 }
        let low = measured.filter { $0.fiber < 5 }
        guard high.count >= 2, low.count >= 2 else { return nil }
        let highAverage = high.map(\.perTen).reduce(0, +) / Double(high.count)
        let lowAverage = low.map(\.perTen).reduce(0, +) / Double(low.count)
        return "Per 10 g of carbs, meals with 5 g or more fiber rose \(signedDouble(highAverage)) \(GlucoseUnit.label). Lower-fiber meals rose \(signedDouble(lowAverage))."
    }

    private func summary(_ measured: [MealImpact], _ data: [Row]) -> some View {
        let average = measured.map(\.rise).reduce(0, +) / measured.count
        let best = data.filter { $0.impact != nil }.min { $0.impact!.rise < $1.impact!.rise }
        let worst = data.filter { $0.impact != nil }.max { $0.impact!.rise < $1.impact!.rise }
        return VStack(alignment: .leading, spacing: 6) {
            Text(filterTag.map { "\($0) meals" } ?? "Your meal responses").font(.headline)
            Text("Average rise \(GlucoseUnit.signed(average)) \(GlucoseUnit.label) across \(measured.count) meals")
                .font(.subheadline)
            if let best, let impact = best.impact {
                Label("Gentlest: \(best.entry.name) (\(GlucoseUnit.signed(impact.rise)))", systemImage: "arrow.down.right.circle")
                    .font(.caption)
                    .foregroundStyle(GlucoseZone.inRange.color)
            }
            if let worst, let impact = worst.impact {
                Label("Biggest spike: \(worst.entry.name) (\(GlucoseUnit.signed(impact.rise)))", systemImage: "arrow.up.right.circle")
                    .font(.caption)
                    .foregroundStyle(GlucoseZone.high.color)
            }
        }
    }
}

struct JournalRow: View {
    let entry: JournalEntry
    let impact: MealImpact?
    let photo: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.quaternary)
                        .frame(width: 72, height: 72)
                        .overlay { Image(systemName: "fork.knife").foregroundStyle(.secondary) }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.name).font(.subheadline.bold()).lineLimit(2)
                    Text(macros).font(.caption).foregroundStyle(.secondary)
                    Text(entry.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if let tags = entry.tags, !tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.tint.opacity(0.15), in: Capsule())
                    }
                }
            }

            if let note = entry.note, !note.isEmpty {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }

            if let impact {
                MealImpactCard(impact: impact)
                CompareToLast(entry: entry, current: impact)
                if Date().timeIntervalSince(entry.date) < 180 * 60 {
                    Text("Still tracking. The 3 hour curve fills in as readings arrive.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(Date().timeIntervalSince(entry.date) < 30 * 60
                     ? "Glucose response appears once a few readings come in after this meal."
                     : "No glucose readings found around this meal.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    private var macros: String {
        var parts = ["\(Int(entry.carbs))g carbs"]
        if let fiber = entry.fiber, fiber > 0 { parts.append("\(Int(fiber))g fiber (\(Int(entry.netCarbs))g net)") }
        if entry.protein > 0 { parts.append("\(Int(entry.protein))g protein") }
        if entry.fat > 0 { parts.append("\(Int(entry.fat))g fat") }
        return parts.joined(separator: " \u{00B7} ")
    }
}

// MARK: Edit tags and notes

struct JournalEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entry: JournalEntry
    @State private var tags: Set<String>
    @State private var note: String

    init(entry: JournalEntry) {
        _entry = State(initialValue: entry)
        _tags = State(initialValue: Set(entry.tags ?? []))
        _note = State(initialValue: entry.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meal") {
                    TextField("Name", text: $entry.name)
                }
                Section("Tags") {
                    SuggestTagsButton(name: entry.name, note: note, date: entry.date, carbs: entry.carbs, tags: $tags)
                    ForEach(JournalTag.all, id: \.self) { tag in
                        Button {
                            if tags.contains(tag) { tags.remove(tag) } else { tags.insert(tag) }
                        } label: {
                            HStack {
                                Text(tag).foregroundStyle(.primary)
                                Spacer()
                                if tags.contains(tag) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                }
                Section("Note") {
                    TextField("What was going on?", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle("Edit Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.tags = JournalTag.all.filter { tags.contains($0) }
                        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
                        MealJournal.shared.update(entry)
                        dismiss()
                    }
                    .disabled(entry.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: Add a photo meal

struct AddJournalMealSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var imageData: Data?
    @State private var name = ""
    @State private var carbs = ""
    @State private var fiber = ""
    @State private var protein = ""
    @State private var fat = ""
    @State private var logToSource = true
    @State private var analyzing = false
    @State private var saving = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Photo") {
                    if let imageData, let image = UIImage(data: imageData) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .frame(maxWidth: .infinity)
                    }
                    Button { showCamera = true } label: { Label("Take Photo", systemImage: "camera") }
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Choose from Library", systemImage: "photo.on.rectangle")
                    }
                    if imageData != nil {
                        Button {
                            Task { await analyze() }
                        } label: {
                            HStack {
                                Label("Estimate with AI", systemImage: "sparkles")
                                if analyzing { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(analyzing)
                    }
                }

                DescribeMealSection(name: $name, carbs: $carbs, fiber: $fiber, protein: $protein, fat: $fat)

                Section("Meal") {
                    TextField("Name", text: $name)
                    numberRow("Carbs (g)", $carbs)
                    numberRow("Fiber (g)", $fiber)
                    numberRow("Protein (g)", $protein)
                    numberRow("Fat (g)", $fat)
                }

                Section {
                    Toggle("Also log to \(DemoMode.enabled ? "this demo" : appModel.selectedSource.label)", isOn: $logToSource)
                } footer: {
                    Text("Logging adds the carbs to your treatments so the glucose response can be measured. Turn it off to keep this in the journal only. If you are offline, it uploads when you are back online.")
                }

                if let message {
                    Section { Text(message).font(.footnote).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Add Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || name.trimmingCharacters(in: .whitespaces).isEmpty || (Double(carbs) ?? 0) <= 0)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    imageData = ImageResizer.resizeForUpload(image)
                }
                .ignoresSafeArea()
            }
            .onChange(of: pickerItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        imageData = ImageResizer.resizeForUpload(image)
                    }
                }
            }
        }
    }

    private func numberRow(_ title: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
        }
    }

    private func analyze() async {
        guard let imageData else { return }
        analyzing = true
        message = nil
        defer { analyzing = false }
        do {
            let items = try await appModel.analyzeMealPhoto(imageData: imageData, userNote: name)
            name = items.map(\.foodName).joined(separator: ", ")
            carbs = String(Int(items.reduce(0) { $0 + $1.carbs }))
            fiber = String(Int(items.reduce(0) { $0 + $1.fiber }))
            protein = String(Int(items.reduce(0) { $0 + $1.protein }))
            fat = String(Int(items.reduce(0) { $0 + $1.fat }))
        } catch {
            message = error.localizedDescription
        }
    }

    private func save() async {
        saving = true
        message = nil
        let finalName = String(name.trimmingCharacters(in: .whitespaces).prefix(60))
        let carbValue = Double(carbs) ?? 0
        let fiberValue = Double(fiber) ?? 0
        let proteinValue = Double(protein) ?? 0
        let fatValue = Double(fat) ?? 0
        if logToSource {
            do {
                try await appModel.logMeal(name: finalName, carbs: carbValue, protein: proteinValue, fat: fatValue, fiber: fiberValue, insulin: nil, photo: imageData)
            } catch {
                message = "Could not log to your data source: \(error.localizedDescription)"
                saving = false
                return
            }
        } else {
            MealJournal.shared.add(name: finalName, carbs: carbValue, protein: proteinValue, fat: fatValue, fiber: fiberValue, photo: imageData)
        }
        saving = false
        dismiss()
    }
}

struct LibraryThumb: View {
    let meal: SavedMeal

    var body: some View {
        if let file = meal.photoFile, let image = UIImage(contentsOfFile: MealJournal.shared.photoURL(file).path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}
