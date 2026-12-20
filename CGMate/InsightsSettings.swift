//
//  InsightsSettings.swift
//  CGMate
//
//  Options screens for the heatmap, compare-over-time and chat label scanning.
//

import SwiftUI

struct InsightsSettingsView: View {
    @AppStorage("statsShowHeatmap") private var showHeatmap = true
    @AppStorage("statsShowCompare") private var showCompare = true
    @AppStorage("heatmapMode") private var heatmapMode = "weekday"
    @AppStorage("heatmapMetric") private var heatmapMetric = "average"
    @AppStorage("heatmapBlockHours") private var blockHours = 1
    @AppStorage("heatmapShowValues") private var showValues = false
    @AppStorage("compareDays") private var compareDays = 7
    @AppStorage("compareShowChart") private var showChart = true
    @AppStorage("compareShowCarbs") private var showCarbs = true
    @AppStorage("compareShowGMI") private var showGMI = true
    @AppStorage("compareShowCV") private var showCV = true

    var body: some View {
        Form {
            Section {
                Toggle("Show heatmap on Statistics", isOn: $showHeatmap)
                if showHeatmap {
                    Picker("Rows", selection: $heatmapMode) {
                        Text("By weekday").tag("weekday")
                        Text("By day").tag("days")
                    }
                    Picker("Shows", selection: $heatmapMetric) {
                        Text("Average glucose").tag("average")
                        Text("Time above range").tag("high")
                        Text("Time below range").tag("low")
                    }
                    Picker("Time blocks", selection: $blockHours) {
                        Text("1 hour").tag(1)
                        Text("2 hours").tag(2)
                        Text("3 hours").tag(3)
                        Text("4 hours").tag(4)
                        Text("6 hours").tag(6)
                    }
                    Toggle("Print values in squares", isOn: $showValues)
                }
            } header: {
                Text("Time-of-Day Heatmap")
            } footer: {
                Text("Uses the range you picked at the top of Statistics. Colors follow Colors & Charts and your target range.")
            }
            Section {
                Toggle("Show compare on Statistics", isOn: $showCompare)
                if showCompare {
                    Picker("Default period", selection: $compareDays) {
                        Text("Today vs yesterday").tag(1)
                        Text("7 days vs prior 7").tag(7)
                        Text("14 days vs prior 14").tag(14)
                        Text("30 days vs prior 30").tag(30)
                    }
                    Toggle("Hourly overlay chart", isOn: $showChart)
                    Toggle("Variability row", isOn: $showCV)
                    Toggle("GMI row", isOn: $showGMI)
                    Toggle("Carbs per day row", isOn: $showCarbs)
                }
            } header: {
                Text("Compare Over Time")
            } footer: {
                Text("Comparing 14 or 30 days needs twice that much history, so set the Statistics range to 30D or longer.")
            }
        }
        .navigationTitle("Heatmap & Compare")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }
}

enum LabelScan {
    static var enabled: Bool { AlertDefaults.bool("chatLabelScanEnabled", true) }

    static var instruction: String {
        let basis = UserDefaults.standard.string(forKey: "labelBasis") ?? "serving"
        let basisText = basis == "container"
            ? "the whole package (multiply the per-serving values by the servings per container)"
            : "one serving exactly as printed"
        return "This is a photo of a NUTRITION FACTS LABEL, not a plated meal. Read the printed numbers exactly and do not estimate from how the food looks. Report one item named after the product if visible. Give values for \(basisText). Set portionGrams to the serving size in grams printed on the label (or the package weight when using the whole package). Use total carbohydrate for carbs, and include protein, fat and fiber. If a value is unreadable, use 0 and say so in your note. "
    }
}

struct ScanSettingsView: View {
    @AppStorage("chatLabelScanEnabled") private var enabled = true
    @AppStorage("labelBasis") private var basis = "serving"

    var body: some View {
        Form {
            Section {
                Toggle("Show \"Scan Nutrition Label\" in chat", isOn: $enabled)
                Picker("Read values for", selection: $basis) {
                    Text("One serving").tag("serving")
                    Text("Whole package").tag("container")
                }
            } header: {
                Text("Label Scanning")
            } footer: {
                Text("In Messages, tap the + button and choose Scan Nutrition Label, then photograph the Nutrition Facts panel. The AI reads the printed numbers and returns the same Item identified, Serving Size and Carbs result as a meal photo. It needs Gemini, OpenAI or Anthropic selected as the AI provider, and it follows your AI data-sharing choice.")
            }
        }
        .navigationTitle("Label Scanning")
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }
}
