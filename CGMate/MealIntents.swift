//
//  MealIntents.swift
//  CGMate
//
//  Siri and Siri AI: journal meals as searchable entities, read intents ("how did my last meal
//  affect my glucose"), and action intents (log a meal, log again, tag a meal).
//
//  Nothing here calculates, suggests or logs insulin.
//
//  The "@AppIntent(.tool)" trait needs the iOS 27.3 SDK. Add SIRI_TOOLS to
//  Build Settings > Swift Compiler > Active Compilation Conditions once you build with Xcode 27.3.
//

import AppIntents
import CoreSpotlight
import SwiftUI

// MARK: Entity

struct JournalMealEntity: AppEntity, IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Meal")
    static let defaultQuery = JournalMealQuery()

    let id: UUID

    @Property(title: "Name")
    var name: String

    @Property(title: "Carbs (g)")
    var carbs: Double

    @Property(title: "Date")
    var date: Date

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(Int(carbs)) g carbs, \(date.formatted(date: .abbreviated, time: .shortened))"
        )
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.displayName = name
        set.contentDescription = "\(Int(carbs)) g carbs, \(date.formatted(date: .abbreviated, time: .shortened))"
        set.keywords = [name, "meal", "food", "carbs"]
        return set
    }

    init(_ entry: JournalEntry) {
        self.id = entry.id
        self.name = entry.name
        self.carbs = entry.carbs
        self.date = entry.date
    }
}

struct JournalMealQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [JournalMealEntity] {
        MealJournal.shared.entries.filter { identifiers.contains($0.id) }.map(JournalMealEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [JournalMealEntity] {
        MealJournal.shared.entries
            .filter { $0.name.localizedCaseInsensitiveContains(string) }
            .prefix(20)
            .map(JournalMealEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [JournalMealEntity] {
        MealJournal.shared.entries.prefix(15).map(JournalMealEntity.init)
    }
}

enum JournalTagOption: String, AppEnum {
    case exercise, sickDay, restaurant, stress, lateNight, homemade, alcohol

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Meal Tag")
    static let caseDisplayRepresentations: [JournalTagOption: DisplayRepresentation] = [
        .exercise: "Exercise",
        .sickDay: "Sick day",
        .restaurant: "Restaurant",
        .stress: "Stress",
        .lateNight: "Late night",
        .homemade: "Homemade",
        .alcohol: "Alcohol"
    ]

    var tagName: String {
        switch self {
        case .exercise: return "Exercise"
        case .sickDay: return "Sick day"
        case .restaurant: return "Restaurant"
        case .stress: return "Stress"
        case .lateNight: return "Late night"
        case .homemade: return "Homemade"
        case .alcohol: return "Alcohol"
        }
    }
}

// Keeps Spotlight, and so Siri, up to date with the journal.
enum MealSpotlight {
    nonisolated static func reindex(_ entries: [JournalEntry]) {
        let entities = entries.prefix(300).map { JournalMealEntity($0) }
        Task.detached {
            try? await CSSearchableIndex.default().indexAppEntities(entities)
        }
    }
}

// MARK: Shared helpers

@MainActor
enum MealResponseService {
    // Glucose readings: demo data, the app's loaded data, or a fresh Nightscout fetch.
    static func readings() async -> [GlucoseEntry]? {
        if DemoMode.enabled { return DemoMode.generate(days: 14).entries }
        if let model = BackgroundRefresh.model, !model.recentEntries.isEmpty { return model.recentEntries }
        let url = UserDefaults.standard.string(forKey: "nightscoutURL") ?? ""
        guard !url.isEmpty else { return nil }
        let client = NightscoutClient(baseURL: url, apiSecret: KeychainStore.load("nightscoutSecret"))
        return try? await client.fetchEntries(days: 14)
    }

    static func impact(for entry: JournalEntry, entries: [GlucoseEntry]) -> MealImpact? {
        let meal = Treatment(carbs: max(entry.carbs, 5), insulin: nil, date: entry.date)
        return MealImpact.compute(entries: entries, treatments: [meal]).first { $0.id == meal.id }
    }

    static func describe(_ entry: JournalEntry, _ impact: MealImpact?) -> String {
        guard let i = impact else {
            return "I don't have enough glucose readings after \(entry.name) to say how it affected you yet."
        }
        let unit = GlucoseUnit.label
        var text = "After \(entry.name), \(Int(entry.carbs)) grams of carbs, your glucose started at \(GlucoseUnit.string(i.baseline)) and peaked at \(GlucoseUnit.string(i.peak)) \(unit) about \(i.minutesToPeak) minutes later, a change of \(GlucoseUnit.signed(i.rise))."
        if i.stayedInRange {
            text += " You stayed in your target range."
        } else if let back = i.minutesToReturn {
            text += " It was back in range after \(back) minutes."
        } else {
            text += " It hadn't come back into range within three hours."
        }
        return text
    }

    static let noDataMessage = "I can't reach your glucose data. Open CGMate once, then ask again."

    // Logs a meal, saving it offline if there is no connection. Never includes insulin.
    static func log(name: String, carbs: Double, protein: Double, fat: Double, fiber: Double, photo: Data?) async throws {
        if let model = BackgroundRefresh.model {
            try await model.logMeal(name: name, carbs: carbs, protein: protein, fat: fat, fiber: fiber, insulin: nil, photo: photo)
            return
        }
        if DemoMode.enabled {
            DemoMode.logged.append(Treatment(carbs: carbs, insulin: nil, date: Date(), notes: name, protein: protein > 0 ? protein : nil, fat: fat > 0 ? fat : nil))
            if carbs > 0 { MealJournal.shared.add(name: name, carbs: carbs, protein: protein, fat: fat, fiber: fiber, photo: photo) }
            return
        }
        let url = UserDefaults.standard.string(forKey: "nightscoutURL") ?? ""
        guard !url.isEmpty else { throw MealIntentError.noConnection }
        let now = Date()
        let client = NightscoutClient(baseURL: url, apiSecret: KeychainStore.load("nightscoutSecret"))
        do {
            try await client.logTreatment(
                carbs: carbs > 0 ? carbs : nil, insulin: nil, notes: name,
                protein: protein > 0 ? protein : nil, fat: fat > 0 ? fat : nil,
                fiber: fiber > 0 ? fiber : nil, date: now
            )
        } catch {
            guard PendingQueue.isConnectivity(error) else { throw error }
            PendingQueue.shared.add(PendingMeal(date: now, name: name, carbs: carbs, protein: protein, fat: fat, fiber: fiber, insulin: nil))
        }
        if carbs > 0 { MealJournal.shared.add(name: name, carbs: carbs, protein: protein, fat: fat, fiber: fiber, photo: photo, date: now) }
    }
}

enum MealIntentError: Error, CustomLocalizedStringResourceConvertible {
    case noConnection
    case loggingOff
    case badCarbs

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noConnection: return "Logging needs a Nightscout connection. Open CGMate to set one up."
        case .loggingOff: return "Logging by Siri is off. You can turn it on in Options, Siri & Shortcuts."
        case .badCarbs: return "That doesn't look right. I can log between 1 and 300 grams of carbs."
        }
    }
}

// MARK: Read intents

#if SIRI_TOOLS
@AppIntent(.tool)
#endif
struct MealResponseIntent: AppIntent {
    static let title: LocalizedStringResource = "Meal Glucose Response"
    static let description = IntentDescription("Tells you how your glucose changed in the three hours after a meal in your journal. Reports numbers only and gives no treatment advice.")
    static let openAppWhenRun = false

    @Parameter(title: "Meal", description: "The journal meal to look up.")
    var meal: JournalMealEntity

    static var parameterSummary: some ParameterSummary { Summary("How did \(\.$meal) affect my glucose") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard SiriSettings.enabled else {
            return .result(value: SiriSettings.disabledMessage, dialog: IntentDialog(stringLiteral: SiriSettings.disabledMessage))
        }
        guard let entry = MealJournal.shared.entries.first(where: { $0.id == meal.id }) else {
            let text = "I couldn't find that meal in your journal."
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))
        }
        guard let readings = await MealResponseService.readings() else {
            return .result(value: MealResponseService.noDataMessage, dialog: IntentDialog(stringLiteral: MealResponseService.noDataMessage))
        }
        let text = MealResponseService.describe(entry, MealResponseService.impact(for: entry, entries: readings))
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

#if SIRI_TOOLS
@AppIntent(.tool)
#endif
struct LastMealResponseIntent: AppIntent {
    static let title: LocalizedStringResource = "Last Meal Glucose Response"
    static let description = IntentDescription("Tells you how your glucose changed after your most recent journal meal that is at least three hours old. Reports numbers only and gives no treatment advice.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard SiriSettings.enabled else {
            return .result(value: SiriSettings.disabledMessage, dialog: IntentDialog(stringLiteral: SiriSettings.disabledMessage))
        }
        let cutoff = Date().addingTimeInterval(-3 * 3600)
        guard let entry = MealJournal.shared.entries.first(where: { $0.date <= cutoff }) ?? MealJournal.shared.entries.first else {
            let text = "Your meal journal is empty."
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))
        }
        guard let readings = await MealResponseService.readings() else {
            return .result(value: MealResponseService.noDataMessage, dialog: IntentDialog(stringLiteral: MealResponseService.noDataMessage))
        }
        let text = MealResponseService.describe(entry, MealResponseService.impact(for: entry, entries: readings))
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

#if SIRI_TOOLS
@AppIntent(.tool)
#endif
struct MealHighlightsIntent: AppIntent {
    static let title: LocalizedStringResource = "Best and Worst Meals This Week"
    static let description = IntentDescription("Names the journal meals from the last 7 days with the smallest and the largest glucose rise. Reports numbers only and gives no treatment advice.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard SiriSettings.enabled else {
            return .result(value: SiriSettings.disabledMessage, dialog: IntentDialog(stringLiteral: SiriSettings.disabledMessage))
        }
        let weekAgo = Date().addingTimeInterval(-7 * 24 * 3600)
        let recent = MealJournal.shared.entries.filter { $0.date >= weekAgo && $0.carbs >= 15 }
        guard !recent.isEmpty else {
            let text = "You haven't logged any meals with 15 or more grams of carbs in the last 7 days."
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))
        }
        guard let readings = await MealResponseService.readings() else {
            return .result(value: MealResponseService.noDataMessage, dialog: IntentDialog(stringLiteral: MealResponseService.noDataMessage))
        }
        let scored: [(JournalEntry, MealImpact)] = recent.compactMap { entry in
            MealResponseService.impact(for: entry, entries: readings).map { (entry, $0) }
        }
        guard scored.count >= 2,
              let gentle = scored.min(by: { $0.1.rise < $1.1.rise }),
              let spike = scored.max(by: { $0.1.rise < $1.1.rise }) else {
            let text = "I need at least two meals with glucose readings after them from the last 7 days to compare."
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))
        }
        let text = "Over the last 7 days, your gentlest meal was \(gentle.0.name) with a change of \(GlucoseUnit.signed(gentle.1.rise)) \(GlucoseUnit.label). Your biggest rise was \(spike.0.name) at \(GlucoseUnit.signed(spike.1.rise))."
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

// MARK: Action intents

#if SIRI_TOOLS
@AppIntent(.tool)
#endif
struct LogMealAgainIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Meal Again"
    static let description = IntentDescription("Logs a past journal meal again right now, with the same carbs, protein, fat and fiber. It never logs or suggests insulin.")
    static let openAppWhenRun = false

    @Parameter(title: "Meal", description: "The journal meal to log again.")
    var meal: JournalMealEntity

    static var parameterSummary: some ParameterSummary { Summary("Log \(\.$meal) again") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard SiriSettings.logCarbsEnabled else { throw MealIntentError.loggingOff }
        guard let entry = MealJournal.shared.entries.first(where: { $0.id == meal.id }) else {
            let text = "I couldn't find that meal in your journal."
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))
        }
        if SiriSettings.confirmLogging {
            try await requestConfirmation(result: .result(dialog: IntentDialog(stringLiteral: "Log \(entry.name), \(Int(entry.carbs)) grams of carbs, again?")))
        }
        let photo = MealJournal.shared.photo(for: entry)?.jpegData(compressionQuality: 0.8)
        try await MealResponseService.log(name: entry.name, carbs: entry.carbs, protein: entry.protein, fat: entry.fat, fiber: entry.fiber ?? 0, photo: photo)
        let text = "Logged \(entry.name) again."
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

#if SIRI_TOOLS
@AppIntent(.tool)
#endif
struct LogMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Meal"
    static let description = IntentDescription("Logs a meal by name with its carbohydrates in grams. Protein, fat and fiber are optional. It never logs or suggests insulin.")
    static let openAppWhenRun = false

    @Parameter(title: "Meal name", description: "What was eaten, such as chicken salad.")
    var name: String

    @Parameter(title: "Carbs (grams)", description: "Total carbohydrates in grams, between 1 and 300.")
    var carbs: Int

    @Parameter(title: "Protein (grams)", description: "Optional protein in grams.", default: 0)
    var protein: Int

    @Parameter(title: "Fat (grams)", description: "Optional fat in grams.", default: 0)
    var fat: Int

    @Parameter(title: "Fiber (grams)", description: "Optional fiber in grams.", default: 0)
    var fiber: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$name) with \(\.$carbs) grams of carbs") {
            \.$protein
            \.$fat
            \.$fiber
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard SiriSettings.logCarbsEnabled else { throw MealIntentError.loggingOff }
        guard (1...300).contains(carbs) else { throw MealIntentError.badCarbs }
        if SiriSettings.confirmLogging {
            try await requestConfirmation(result: .result(dialog: IntentDialog(stringLiteral: "Log \(name), \(carbs) grams of carbs?")))
        }
        try await MealResponseService.log(
            name: name, carbs: Double(carbs), protein: Double(max(0, protein)),
            fat: Double(max(0, fat)), fiber: Double(max(0, fiber)), photo: nil
        )
        let text = "Logged \(name), \(carbs) grams of carbs."
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

#if SIRI_TOOLS
@AppIntent(.tool)
#endif
struct TagMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Tag or Add a Note to a Meal"
    static let description = IntentDescription("Adds a tag, a note, or both to a meal in the journal.")
    static let openAppWhenRun = false

    @Parameter(title: "Meal", description: "The journal meal to update.")
    var meal: JournalMealEntity

    @Parameter(title: "Tag", description: "Optional tag, such as Restaurant or Exercise.")
    var tag: JournalTagOption?

    @Parameter(title: "Note", description: "Optional note to add to the meal.")
    var note: String?

    static var parameterSummary: some ParameterSummary { Summary("Update \(\.$meal)") { \.$tag; \.$note } }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard var entry = MealJournal.shared.entries.first(where: { $0.id == meal.id }) else {
            let text = "I couldn't find that meal in your journal."
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))
        }
        var changed = false
        if let tag {
            var tags = entry.tags ?? []
            if !tags.contains(tag.tagName) { tags.append(tag.tagName); entry.tags = tags; changed = true }
        }
        if let note, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            entry.note = (entry.note ?? "").isEmpty ? trimmed : (entry.note ?? "") + "\n" + trimmed
            changed = true
        }
        guard changed else {
            let text = "Nothing to add. Give me a tag or a note."
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))
        }
        MealJournal.shared.update(entry)
        let text = "Updated \(entry.name)."
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}
