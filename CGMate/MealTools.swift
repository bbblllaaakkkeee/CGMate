//
//  MealTools.swift
//  CGMate
//
//  Logic behind the meal photo extras: preferences, prompt hints, learned corrections,
//  follow-up reminders, past-meal lookups and text or recipe lookups.
//

import SwiftUI
import UserNotifications

enum MealMenu {
    static let marker = "[menu]"
}

enum MealPrefs {
    static var master: Bool { AlertDefaults.bool("mealToolsMaster", true) }

    static func on(_ key: String, _ fallback: Bool = true) -> Bool {
        master && AlertDefaults.bool(key, fallback)
    }

    static var scaler: Bool { on("mealScaler") }
    static var leftover: Bool { on("mealLeftoverPhoto") }
    static var showNet: Bool { on("mealShowNet") }
    static var logNet: Bool { on("mealLogNet", false) }
    static var learn: Bool { on("mealLearn") }
    static var history: Bool { on("mealHistoryHint") }
    static var pairing: Bool { on("mealPairing") }
    static var followUp: Bool { on("mealFollowUp") }
    static var followUpMinutes: Int { AlertDefaults.int("mealFollowUpMinutes", 120) }
    static var quickNotes: Bool { on("mealQuickNotes") }
    static var references: Bool { on("mealUseReferences") }
    static var menuScan: Bool { on("mealMenuScan") }
    static var lookup: Bool { on("mealLookup") }
    static var barcodeFallback: Bool { on("mealBarcodeFallback") }
    static var foodReport: Bool { on("statsShowFoodReport") }

    static let defaultQuickNotes = "about half of it\nrestaurant portion\nno sauce\nextra large"

    static var quickNoteList: [String] {
        let raw = UserDefaults.standard.string(forKey: "mealQuickNoteList") ?? defaultQuickNotes
        return raw.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func loggedCarbs(_ carbs: Double, fiber: Double) -> Double {
        logNet ? max(0, carbs - fiber) : carbs
    }
}

// MARK: Prompt additions

enum MealPhotoMode {
    case menu, leftover

    var instruction: String {
        switch self {
        case .menu:
            return "This is a photo of a RESTAURANT MENU, not a meal. List each dish you can read (up to 12) as a separate item, using the dish name as foodName. Estimate one normal serving of each dish with portionGrams, carbs, protein, fat and fiber. If the menu prints nutrition values, use those exactly. "
        case .leftover:
            return "This photo shows only the food LEFT OVER on the plate after eating. List just the food still visible, each as a separate item, and estimate the nutrition of only what remains. If the plate is empty, return one item named Empty plate with zeros. "
        }
    }
}

enum MealPrompt {
    nonisolated(unsafe) static var pendingMode: MealPhotoMode?
    nonisolated(unsafe) static var lastWasMenu = false

    static func takeMode() -> MealPhotoMode? {
        let m = pendingMode
        pendingMode = nil
        lastWasMenu = (m == .menu)
        return m
    }

    static var extras: String {
        var s = ""
        if MealPrefs.references {
            s += " If a fork, spoon, coin, hand, cup or standard dinner plate is visible, use it as a size reference for portions."
        }
        let plate = (UserDefaults.standard.string(forKey: "mealPlateNote") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if MealPrefs.on("mealPromptHints"), !plate.isEmpty {
            s += " Note about my dishes: \(plate)."
        }
        s += MealCorrections.hint()
        return s
    }
}

// MARK: Learned corrections

struct MealCorrection: Codable, Equatable {
    var name: String
    var carbsPer100g: Double
    var proteinPer100g: Double
    var fatPer100g: Double
    var date: Date
}

enum MealCorrections {
    private static let key = "mealCorrections"

    static var all: [MealCorrection] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([MealCorrection].self, from: data) else { return [] }
        return list
    }

    private static func save(_ list: [MealCorrection]) {
        if let data = try? JSONEncoder().encode(Array(list.prefix(40))) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    private static func density(_ item: MealItem) -> (c: Double, p: Double, f: Double)? {
        guard item.portionGrams > 5 else { return nil }
        let k = 100 / item.portionGrams
        return (item.carbs * k, item.protein * k, item.fat * k)
    }

    static func record(original: [MealItem], final: [MealItem]) {
        guard MealPrefs.learn else { return }
        var list = all
        for item in final {
            guard let new = density(item) else { continue }
            let name = item.foodName.trimmingCharacters(in: .whitespaces).lowercased()
            guard !name.isEmpty, name != "new item" else { continue }
            var changed = false
            if let old = original.first(where: { $0.id == item.id }) {
                if let oldD = density(old) {
                    let base = max(oldD.c, 5)
                    changed = abs(new.c - oldD.c) / base >= 0.10
                } else {
                    changed = true
                }
                if old.foodName != item.foodName { changed = true }
            } else {
                changed = true
            }
            guard changed else { continue }
            list.removeAll { $0.name == name }
            list.insert(MealCorrection(name: name, carbsPer100g: new.c, proteinPer100g: new.p, fatPer100g: new.f, date: Date()), at: 0)
        }
        save(list)
    }

    static func hint() -> String {
        guard MealPrefs.learn else { return "" }
        let list = all.prefix(12)
        guard !list.isEmpty else { return "" }
        let lines = list.map { String(format: "%@: about %.0f g carbs, %.0f g protein, %.0f g fat per 100 g", $0.name, $0.carbsPer100g, $0.proteinPer100g, $0.fatPer100g) }
        return " The user has corrected earlier estimates. When the same food appears, prefer these values: " + lines.joined(separator: "; ") + "."
    }
}

// MARK: Hooks after logging

enum MealHooks {
    static func afterLog(name: String, original: [MealItem], final: [MealItem]) {
        MealCorrections.record(original: original, final: final)
        if MealPrefs.followUp {
            MealFollowUp.schedule(name: name, minutes: MealPrefs.followUpMinutes)
        }
    }
}

enum MealFollowUp {
    static func schedule(name: String, minutes: Int) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Check in on your meal"
            content.body = "It has been \(minutes >= 60 ? "\(minutes / 60) hr" : "\(minutes) min") since \(name.isEmpty ? "your meal" : name). Open CGMate to see how it landed."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(10, minutes) * 60), repeats: false)
            center.add(UNNotificationRequest(identifier: "mealFollowUp-\(UUID().uuidString)", content: content, trigger: trigger))
        }
    }

    static func cancelAll() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { reqs in
            let ids = reqs.map(\.identifier).filter { $0.hasPrefix("mealFollowUp-") }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }
}

// MARK: Past meals and insights

struct MealRow: Identifiable {
    let id: UUID
    let entry: JournalEntry
    let impact: MealImpact?

    var normalizedRise: Double? {
        guard let impact, entry.carbs >= 10 else { return nil }
        return Double(impact.rise) / entry.carbs * 30
    }
}

enum MealInsights {
    nonisolated(unsafe) private static var cache: (key: String, rows: [MealRow])?

    static func rows(appModel: AppModel, days: Int) -> [MealRow] {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        let entries = MealJournal.shared.entries.filter { $0.date >= cutoff }
        let key = "\(entries.count)-\(days)-\(appModel.recentEntries.count)-\(appModel.recentEntries.last?.date.timeIntervalSince1970 ?? 0)"
        if let cache, cache.key == key { return cache.rows }
        let rows = entries.sorted { $0.date > $1.date }.map {
            MealRow(id: $0.id, entry: $0, impact: appModel.journalImpact(for: $0))
        }
        cache = (key, rows)
        return rows
    }

    private static let stop: Set<String> = ["with", "and", "the", "fried", "grilled", "cooked", "raw", "fresh", "plain", "made", "from", "style", "whole", "natural"]

    static func tokens(_ s: String) -> Set<String> {
        Set(s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 3 && !stop.contains($0) })
    }

    static func similar(to items: [MealItem], rows: [MealRow], before: Date) -> [MealRow] {
        let mine = tokens(items.map(\.foodName).joined(separator: " "))
        let carbs = items.reduce(0) { $0 + $1.carbs }
        guard !mine.isEmpty else { return [] }
        return rows.filter { row in
            guard row.impact != nil, row.entry.date < before.addingTimeInterval(-600) else { return false }
            let theirs = tokens(row.entry.name)
            guard !theirs.isEmpty else { return false }
            let overlap = Double(mine.intersection(theirs).count)
            guard overlap >= 1, overlap / Double(min(mine.count, theirs.count)) >= 0.5 else { return false }
            if carbs > 5, row.entry.carbs > 5 {
                let ratio = row.entry.carbs / carbs
                return ratio >= 0.5 && ratio <= 2
            }
            return true
        }
    }

    struct Pairing {
        let label: String
        let gain: Double
        let withCount: Int
        let withoutCount: Int
    }

    static func pairing(rows: [MealRow], protein: Double, fiber: Double) -> Pairing? {
        let usable = rows.filter { $0.normalizedRise != nil && $0.entry.carbs >= 15 && $0.entry.carbs <= 120 }
        func avg(_ r: [MealRow]) -> Double { r.compactMap(\.normalizedRise).reduce(0, +) / Double(max(r.count, 1)) }
        var best: Pairing?
        if protein < 20 {
            let hi = usable.filter { $0.entry.protein >= 20 }
            let lo = usable.filter { $0.entry.protein < 20 }
            if hi.count >= 3, lo.count >= 3 {
                let gain = avg(lo) - avg(hi)
                if gain >= 15 { best = Pairing(label: "20 g or more protein", gain: gain, withCount: hi.count, withoutCount: lo.count) }
            }
        }
        if fiber < 5 {
            let hi = usable.filter { ($0.entry.fiber ?? 0) >= 5 }
            let lo = usable.filter { ($0.entry.fiber ?? 0) < 5 }
            if hi.count >= 3, lo.count >= 3 {
                let gain = avg(lo) - avg(hi)
                if gain >= 15, gain > (best?.gain ?? 0) {
                    best = Pairing(label: "5 g or more fiber", gain: gain, withCount: hi.count, withoutCount: lo.count)
                }
            }
        }
        return best
    }
}

// MARK: Text and recipe lookup

enum MealLookupKind: String, CaseIterable, Identifiable {
    case restaurant = "Restaurant or description"
    case recipe = "Recipe link"
    var id: String { rawValue }
}

extension AppModel {
    private static let lookupSchema = "Respond with ONLY a compact JSON object, no other text, in this exact format: {\"items\": [{\"foodName\": \"name\", \"portionGrams\": 150, \"carbs\": 30, \"protein\": 25, \"fat\": 5, \"fiber\": 3}]}. "

    func lookupMealText(kind: MealLookupKind, query: String) async throws -> [MealItem] {
        var instructions = "You are a nutrition lookup assistant for someone counting carbs. " + Self.lookupSchema
        var prompt = query
        switch kind {
        case .restaurant:
            instructions += "Use the restaurant's published nutrition information when you know it, otherwise give your best estimate. Use one item per distinct dish or component, and include the restaurant name in foodName when one is given."
        case .recipe:
            guard let url = URL(string: query.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme?.hasPrefix("http") == true else {
                throw NSError(domain: "CGMate", code: 40, userInfo: [NSLocalizedDescriptionKey: "That doesn't look like a web link."])
            }
            let text = try await Self.fetchRecipeText(url)
            instructions += "Estimate nutrition PER SERVING of the recipe on the page. If the page lists nutrition facts, use them. Return exactly one item named after the recipe, with portionGrams for one serving if known."
            prompt = "Recipe page content:\n" + text
        }
        let raw = try await respondUsingSelectedProvider(instructions: instructions, prompt: prompt)
        var cleaned = raw
        if let a = raw.firstIndex(of: "{"), let b = raw.lastIndex(of: "}"), a < b { cleaned = String(raw[a...b]) }
        guard let items = MealPhotoAnalysis.parse(from: cleaned), !items.isEmpty else {
            throw NSError(domain: "CGMate", code: 41, userInfo: [NSLocalizedDescriptionKey: "Couldn't understand the lookup result. Try describing it a little differently."])
        }
        return items
    }

    private static func fetchRecipeText(_ url: URL) async throws -> String {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        var structured = ""
        if let regex = try? NSRegularExpression(pattern: "<script[^>]*ld\\+json[^>]*>(.*?)</script>", options: [.dotMatchesLineSeparators, .caseInsensitive]) {
            let range = NSRange(html.startIndex..., in: html)
            for match in regex.matches(in: html, range: range) {
                if let r = Range(match.range(at: 1), in: html) {
                    let chunk = String(html[r])
                    if chunk.contains("recipeIngredient") || chunk.contains("nutrition") { structured += chunk.prefix(4000) + "\n" }
                }
            }
        }
        var plain = html
        for pattern in ["<script.*?</script>", "<style.*?</style>", "<[^>]+>"] {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) {
                plain = regex.stringByReplacingMatches(in: plain, range: NSRange(plain.startIndex..., in: plain), withTemplate: " ")
            }
        }
        plain = plain.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return String((structured + plain).prefix(9000))
    }

    func sendMealLookup(kind: MealLookupKind, query: String) async {
        guard let convoID = activeConversationID else { return }
        let userMessage = ChatMessage(text: kind == .recipe ? "Recipe: \(query)" : query, isFromUser: true)
        let thinking = ChatMessage(text: "", isFromUser: false, isThinking: true)
        await MainActor.run {
            if let index = conversations.firstIndex(where: { $0.id == convoID }) {
                conversations[index].messages.append(userMessage)
                conversations[index].messages.append(thinking)
                if conversations[index].title == "New Conversation" {
                    conversations[index].title = String(query.prefix(30))
                }
            }
        }
        do {
            let items = try await lookupMealText(kind: kind, query: query)
            await MainActor.run {
                if let index = conversations.firstIndex(where: { $0.id == convoID }),
                   let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinking.id }) {
                    var updated = conversations[index].messages[msgIndex]
                    updated.text = ""
                    updated.isThinking = false
                    updated.mealName = items.map(\.foodName).joined(separator: ", ")
                    updated.mealCarbs = items.reduce(0) { $0 + $1.carbs }
                    updated.mealProtein = items.reduce(0) { $0 + $1.protein }
                    updated.mealFat = items.reduce(0) { $0 + $1.fat }
                    updated.mealFiber = items.reduce(0) { $0 + $1.fiber }
                    updated.mealItems = items
                    conversations[index].messages[msgIndex] = updated
                }
                saveConversations()
            }
        } catch {
            await MainActor.run {
                if let index = conversations.firstIndex(where: { $0.id == convoID }),
                   let msgIndex = conversations[index].messages.firstIndex(where: { $0.id == thinking.id }) {
                    conversations[index].messages[msgIndex] = ChatMessage(text: "Sorry, I couldn't look that up: \(error.localizedDescription)", isFromUser: false)
                }
                saveConversations()
            }
        }
    }

    // Reads a photo of what is left on the plate, so it can be subtracted from the meal.
    func analyzeLeftovers(imageData: Data) async throws -> [MealItem] {
        MealPrompt.pendingMode = .leftover
        return try await analyzeMealPhoto(imageData: imageData, userNote: "")
    }
}
