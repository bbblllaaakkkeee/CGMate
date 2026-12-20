//
//  NightscoutTools.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//
import Foundation
import FoundationModels

struct GetGlucoseTool: Tool {
    let name = "getRecentGlucose"
    let description = "Gets the most recent glucose readings and trend for the user."
    
    @Generable
    struct Arguments {
        @Guide(description: "How many hours back to look, e.g. 3 or 24")
        let hoursBack: Int
    }
    
    let appModel: AppModel
    
    func call(arguments: Arguments) async throws -> String {
        let cutoff = Calendar.current.date(byAdding: .hour, value: -arguments.hoursBack, to: Date()) ?? Date()
        let entries = appModel.recentEntries.filter { $0.date >= cutoff }.sorted { $0.date > $1.date }
        
        guard !entries.isEmpty else { return "No glucose data available for that time range." }
        
        let latest = entries.first!
        let average = entries.reduce(0) { $0 + $1.sgv } / entries.count
        let high = entries.map { $0.sgv }.max() ?? 0
        let low = entries.map { $0.sgv }.min() ?? 0
        
        return """
        Latest reading: \(latest.sgv) mg/dL at \(latest.date.formatted(date: .omitted, time: .shortened)).
        Over the last \(arguments.hoursBack) hours: average \(average) mg/dL, high \(high), low \(low), \(entries.count) readings total.
        """
    }
}

struct GetTreatmentsTool: Tool {
    let name = "getRecentTreatments"
    let description = "Gets recent carb and insulin entries logged for the user."
    
    @Generable
    struct Arguments {
        @Guide(description: "How many hours back to look, e.g. 3 or 24")
        let hoursBack: Int
    }
    
    let appModel: AppModel
    
    func call(arguments: Arguments) async throws -> String {
        let cutoff = Calendar.current.date(byAdding: .hour, value: -arguments.hoursBack, to: Date()) ?? Date()
        let treatments = appModel.recentTreatments.filter { $0.date >= cutoff }.sorted { $0.date > $1.date }
        
        guard !treatments.isEmpty else { return "No treatments logged in that time range." }
        
        let totalCarbs = treatments.reduce(0.0) { $0 + ($1.carbs ?? 0) }
        let totalInsulin = treatments.reduce(0.0) { $0 + ($1.insulin ?? 0) }
        
        let details = treatments.prefix(5).map { t in
            "\(t.date.formatted(date: .omitted, time: .shortened)): \(t.carbs ?? 0)g carbs, \(t.insulin ?? 0)u insulin"
        }.joined(separator: "; ")
        
        return "Last \(arguments.hoursBack) hours: \(totalCarbs)g total carbs, \(totalInsulin)u total insulin. Recent entries: \(details)"
    }
}

struct LogTreatmentTool: Tool {
    let name = "logTreatment"
    let description = "Logs a new carb and/or insulin entry to the user's Nightscout account."
    
    @Generable
    struct Arguments {
        @Guide(description: "Grams of carbs to log, or 0 if none")
        let carbs: Double
        @Guide(description: "Units of insulin to log, or 0 if none")
        let insulin: Double
    }
    
    let appModel: AppModel
    
    func call(arguments: Arguments) async throws -> String {
        if DemoMode.enabled {
            try? await appModel.logMeal(name: "Logged from chat", carbs: arguments.carbs, protein: 0, fat: 0, insulin: arguments.insulin, addToJournal: false)
            return "Logged \(arguments.carbs)g carbs and \(arguments.insulin)u insulin in demo mode. Nothing was saved to a real account."
        }
        let client = NightscoutClient(baseURL: appModel.nightscoutURL, apiSecret: appModel.nightscoutSecret)
        
        do {
            try await client.logTreatment(
                carbs: arguments.carbs > 0 ? arguments.carbs : nil,
                insulin: arguments.insulin > 0 ? arguments.insulin : nil
            )
            await appModel.loadData()

            return "Logged \(arguments.carbs)g carbs and \(arguments.insulin)u insulin to Nightscout successfully."
        } catch {
            return "Failed to log treatment: \(error.localizedDescription)"
        }
    }
}
