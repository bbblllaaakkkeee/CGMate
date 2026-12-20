//
//  AIExtras.swift
//  CGMate
//
//  On-device Apple Intelligence helpers: describe a meal in words, suggest journal tags,
//  and search the journal in plain language. Everything here runs on the phone.
//

import SwiftUI
import FoundationModels

// MARK: Generable shapes

@Generable
struct ParsedFoodItem {
    @Guide(description: "Name of one food, such as scrambled eggs")
    var name: String
    @Guide(description: "Typical carbohydrates in grams for the amount described")
    var carbs: Double
    @Guide(description: "Typical protein in grams for the amount described")
    var protein: Double
    @Guide(description: "Typical fat in grams for the amount described")
    var fat: Double
    @Guide(description: "Typical fiber in grams for the amount described")
    var fiber: Double
}

@Generable
struct ParsedMealText {
    @Guide(description: "A short name for the whole meal, such as Eggs, toast and banana")
    var mealName: String
    @Guide(description: "Each separate food in the meal")
    var items: [ParsedFoodItem]
}

@Generable
struct SuggestedTags {
    @Guide(description: "Zero to three tags that clearly apply, chosen only from: Exercise, Sick day, Restaurant, Stress, Late night, Homemade, Alcohol")
    var tags: [String]
}

@Generable
struct JournalSearchFilter {
    @Guide(description: "A word or phrase the meal name should contain, such as pasta. Leave empty if none.")
    var nameContains: String?
    @Guide(description: "One tag from: Exercise, Sick day, Restaurant, Stress, Late night, Homemade, Alcohol. Leave empty if none.")
    var tag: String?
    @Guide(description: "Only meals whose glucose rise was at least this much, in the user's glucose unit. Leave empty if not asked.")
    var minRise: Double?
    @Guide(description: "Only meals whose glucose rise was at most this much, in the user's glucose unit. Leave empty if not asked.")
    var maxRise: Double?
    @Guide(description: "Only meals whose glucose peak went above this value, in the user's glucose unit. Leave empty if not asked.")
    var peakAbove: Double?
    @Guide(description: "Only meals from this many days back. Leave empty if no time range was asked.")
    var daysBack: Int?
}

extension JournalSearchFilter {
    func matches(entry: JournalEntry, impact: MealImpact?) -> Bool {
        if let nameContains, !nameContains.isEmpty,
           !entry.name.localizedCaseInsensitiveContains(nameContains),
           !(entry.note ?? "").localizedCaseInsensitiveContains(nameContains) { return false }
        if let tag, !tag.isEmpty, !(entry.tags ?? []).contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) { return false }
        if let daysBack, daysBack > 0, entry.date < Date().addingTimeInterval(-Double(daysBack) * 86400) { return false }
        if minRise != nil || maxRise != nil || peakAbove != nil {
            guard let impact else { return false }
            if let minRise, impact.rise < GlucoseUnit.toMgdl(minRise) { return false }
            if let maxRise, impact.rise > GlucoseUnit.toMgdl(maxRise) { return false }
            if let peakAbove, impact.peak <= GlucoseUnit.toMgdl(peakAbove) { return false }
        }
        return true
    }

    var summary: String {
        var parts: [String] = []
        if let nameContains, !nameContains.isEmpty { parts.append("\"\(nameContains)\"") }
        if let tag, !tag.isEmpty { parts.append("tagged \(tag)") }
        if let minRise { parts.append("rise of at least \(Int(minRise))") }
        if let maxRise { parts.append("rise of at most \(Int(maxRise))") }
        if let peakAbove { parts.append("peak above \(Int(peakAbove))") }
        if let daysBack, daysBack > 0 { parts.append("last \(daysBack) days") }
        return parts.isEmpty ? "No filter understood" : parts.joined(separator: ", ")
    }
}

// MARK: On-device calls

enum OnDeviceAI {
    static var available: Bool { SystemLanguageModel.default.availability == .available }

    static let unavailableMessage = "Apple Intelligence isn't available on this device right now. Check Settings, Apple Intelligence & Siri."

    static func parseMeal(_ text: String) async throws -> ParsedMealText {
        let session = LanguageModelSession(instructions: "You turn a short description of a meal into separate foods with typical nutrition values for the amounts described. Use common serving sizes when no amount is given. Report only what was described.")
        return try await session.respond(to: text, generating: ParsedMealText.self).content
    }

    static func suggestTags(name: String, note: String, date: Date, carbs: Double) async throws -> [String] {
        let hour = Calendar.current.component(.hour, from: date)
        let prompt = "Meal: \(name). Note: \(note.isEmpty ? "none" : note). Eaten at \(hour):00. Carbs: \(Int(carbs)) g. Pick tags only if the meal name, note or time clearly supports them. Late night means eaten after 10 pm or before 4 am."
        let session = LanguageModelSession(instructions: "You label meals in a diabetes journal with a few tags. Be conservative, and return no tags when nothing is clear.")
        let result = try await session.respond(to: prompt, generating: SuggestedTags.self).content
        return result.tags.compactMap { tag in JournalTag.all.first { $0.caseInsensitiveCompare(tag) == .orderedSame } }
    }

    static func interpretSearch(_ query: String) async throws -> JournalSearchFilter {
        let session = LanguageModelSession(instructions: "You turn a plain-language search of a meal journal into a filter. Glucose values are in \(GlucoseUnit.label). 'Spiked' or 'went high' means a large rise. 'Gentle' means a small rise. Only set fields the user asked for.")
        return try await session.respond(to: query, generating: JournalSearchFilter.self).content
    }
}

// MARK: Describe a meal (Add Meal sheet)

struct DescribeMealSection: View {
    @Binding var name: String
    @Binding var carbs: String
    @Binding var fiber: String
    @Binding var protein: String
    @Binding var fat: String
    @State private var text = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Section {
            TextField("Two eggs, toast and a banana", text: $text, axis: .vertical)
                .lineLimit(1...3)
            Button {
                Task { await fill() }
            } label: {
                HStack {
                    Label("Fill in with Apple Intelligence", systemImage: "sparkles")
                    if busy { Spacer(); ProgressView() }
                }
            }
            .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if let message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Describe it")
        } footer: {
            Text("Runs on your iPhone. Nothing is sent anywhere. Check the numbers before you save, because they are estimates.")
        }
    }

    private func fill() async {
        guard OnDeviceAI.available else { message = OnDeviceAI.unavailableMessage; return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            let meal = try await OnDeviceAI.parseMeal(text)
            guard !meal.items.isEmpty else { message = "I couldn't find any foods in that."; return }
            name = meal.mealName
            carbs = String(Int(meal.items.reduce(0) { $0 + $1.carbs }.rounded()))
            fiber = String(Int(meal.items.reduce(0) { $0 + $1.fiber }.rounded()))
            protein = String(Int(meal.items.reduce(0) { $0 + $1.protein }.rounded()))
            fat = String(Int(meal.items.reduce(0) { $0 + $1.fat }.rounded()))
            message = meal.items.map { "\($0.name): \(Int($0.carbs.rounded())) g carbs" }.joined(separator: "\n")
        } catch {
            message = "Couldn't read that: \(error.localizedDescription)"
        }
    }
}

// MARK: Suggest tags (Edit sheet)

struct SuggestTagsButton: View {
    let name: String
    let note: String
    let date: Date
    let carbs: Double
    @Binding var tags: Set<String>
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Button {
            Task { await suggest() }
        } label: {
            HStack {
                Label("Suggest tags", systemImage: "sparkles")
                if busy { Spacer(); ProgressView() }
            }
        }
        .disabled(busy)
        if let message {
            Text(message).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func suggest() async {
        guard OnDeviceAI.available else { message = OnDeviceAI.unavailableMessage; return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            let suggested = try await OnDeviceAI.suggestTags(name: name, note: note, date: date, carbs: carbs)
            if suggested.isEmpty {
                message = "Nothing clearly applies."
            } else {
                tags.formUnion(suggested)
                message = "Added: " + suggested.joined(separator: ", ")
            }
        } catch {
            message = "Couldn't suggest tags: \(error.localizedDescription)"
        }
    }
}

// MARK: Ask the coach about something

enum AskCoach {
    @MainActor
    static func aboutMeal(_ entry: JournalEntry, impact: MealImpact?) {
        let facts = MealResponseService.describe(entry, impact)
        var prompt = "Let's talk about this meal. \(facts)"
        if let tags = entry.tags, !tags.isEmpty { prompt += " Tags: \(tags.joined(separator: ", "))." }
        if let note = entry.note, !note.isEmpty { prompt += " My note: \(note)." }
        prompt += " What patterns do you see from my other meals, and is there anything worth raising with my care team? Please don't suggest insulin doses."
        CoachRouter.send(.ask(prompt))
    }

    @MainActor
    static func aboutReading(_ entry: GlucoseEntry) {
        let when = entry.date.formatted(date: .abbreviated, time: .shortened)
        let prompt = "Look at my glucose around \(when). The reading then was \(GlucoseUnit.string(entry.sgv)) \(GlucoseUnit.label). What was going on before and after it, including meals, tags and any therapy changes? Please don't suggest insulin doses."
        CoachRouter.send(.ask(prompt))
    }
}
