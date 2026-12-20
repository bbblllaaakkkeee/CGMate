//
//  DataExport.swift
//  CGMate
//
//  Exports your glucose readings, meals and journal as CSV files you can share or save.
//

import SwiftUI
import UIKit

enum DataExport {
    private static func escape(_ text: String) -> String {
        let clean = text.replacingOccurrences(of: "\n", with: " ")
        return clean.contains(",") || clean.contains("\"") ? "\"" + clean.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : clean
    }

    @MainActor
    static func build(appModel: AppModel) -> [URL] {
        let iso = ISO8601DateFormatter()
        var files: [URL] = []
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("CGMate-Export-\(Int(Date().timeIntervalSince1970))")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        func write(_ name: String, _ lines: [String]) {
            let url = folder.appendingPathComponent(name)
            if (try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)) != nil {
                files.append(url)
            }
        }

        let glucose = appModel.recentEntries.sorted { $0.date < $1.date }
            .map { "\(iso.string(from: $0.date)),\($0.sgv),\(String(format: "%.1f", Double($0.sgv) / GlucoseUnit.factor))" }
        write("glucose.csv", ["timestamp,mg_dl,mmol_l"] + glucose)

        let treatments = appModel.recentTreatments.sorted { $0.date < $1.date }.map { t in
            [iso.string(from: t.date), t.carbs.map { String($0) } ?? "", t.protein.map { String($0) } ?? "", t.fat.map { String($0) } ?? "", t.insulin.map { String($0) } ?? "", escape(t.notes ?? "")].joined(separator: ",")
        }
        write("treatments.csv", ["timestamp,carbs_g,protein_g,fat_g,insulin_units,notes"] + treatments)

        let journal = MealJournal.shared.entries.sorted { $0.date < $1.date }.map { entry -> String in
            let impact = appModel.journalImpact(for: entry)
            return [
                iso.string(from: entry.date), escape(entry.name), String(entry.carbs), String(entry.fiber ?? 0),
                String(entry.protein), String(entry.fat), escape((entry.tags ?? []).joined(separator: ";")), escape(entry.note ?? ""),
                impact.map { String($0.baseline) } ?? "", impact.map { String($0.peak) } ?? "", impact.map { String($0.rise) } ?? ""
            ].joined(separator: ",")
        }
        write("meal_journal.csv", ["timestamp,meal,carbs_g,fiber_g,protein_g,fat_g,tags,note,baseline_mg_dl,peak_mg_dl,rise_mg_dl"] + journal)
        return files
    }
}

struct ExportDataView: View {
    @Environment(AppModel.self) private var appModel
    @State private var files: [URL] = []
    @State private var showShare = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Glucose readings", value: appModel.recentEntries.count.formatted())
                LabeledContent("Treatments", value: appModel.recentTreatments.count.formatted())
                LabeledContent("Journal meals", value: MealJournal.shared.entries.count.formatted())
            } footer: {
                Text("Exports the data currently loaded in the app as three CSV files: glucose.csv, treatments.csv and meal_journal.csv. Choose a longer range on the Statistics tab first to include more days. Files are only created when you tap Export and go where you send them.")
            }
            Section {
                Button {
                    files = DataExport.build(appModel: appModel)
                    showShare = !files.isEmpty
                } label: {
                    Label("Export CSV Files", systemImage: "square.and.arrow.up")
                }
            }
        }
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
        .navigationTitle("Export Data")
        .sheet(isPresented: $showShare) { ShareSheet(items: files) }
    }
}
