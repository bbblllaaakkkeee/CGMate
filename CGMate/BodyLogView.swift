//
//  BodyLogView.swift
//  CGMate
//
//  Estimated A1C from your CGM, lab A1C results, and a weight log.
//

import SwiftUI
import Charts

struct BodyLogView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var store = BodyStore.shared
    @State private var health = HealthSync.shared
    @State private var showAddWeight = false
    @State private var showAddA1C = false
    @AppStorage(WeightUnit.key) private var weightUnit = "lb"

    private var estimatedA1C: Double? {
        let average = appModel.stats.average
        guard average > 0 else { return nil }
        return (Double(average) + 46.7) / 28.7
    }

    private func shown(_ kg: Double) -> Double {
        WeightUnit.chartValue(kg: kg)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Estimated A1C") {
                    if let estimated = estimatedA1C {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(String(format: "%.1f%%", estimated)).font(.largeTitle.bold())
                                Text("From your \(appModel.rangeTitle) average of \(GlucoseUnit.string(appModel.stats.average)) \(GlucoseUnit.label)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(String(format: "GMI %.1f%%", appModel.stats.gmi)).font(.subheadline.bold())
                                Text("Glucose Management Indicator").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        Text("Estimates can differ from a lab A1C by half a point or more. Longer ranges are more reliable.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Not enough glucose data yet.").foregroundStyle(.secondary)
                    }
                }

                Section {
                    ForEach(store.a1cs) { entry in
                        HStack {
                            Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                            Spacer()
                            Text(String(format: "%.1f%%", entry.value)).font(.headline)
                        }
                    }
                    .onDelete { offsets in
                        offsets.map { store.a1cs[$0].id }.forEach { store.deleteA1C($0) }
                    }
                    Button("Add Lab A1C", systemImage: "plus.circle") { showAddA1C = true }
                } header: {
                    Text("Lab A1C")
                }

                Section {
                    if store.weights.count > 1 {
                        Chart(store.weights) { entry in
                            LineMark(x: .value("Date", entry.date), y: .value("Weight", shown(entry.kg)))
                            PointMark(x: .value("Date", entry.date), y: .value("Weight", shown(entry.kg)))
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 140)
                    }
                    ForEach(store.weights.prefix(30)) { entry in
                        HStack {
                            Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                            if entry.sourceID != nil {
                                Image(systemName: "heart.fill").font(.caption2).foregroundStyle(.pink)
                            }
                            Spacer()
                            Text(WeightUnit.string(kg: entry.kg)).font(.headline)
                        }
                    }
                    .onDelete { offsets in
                        offsets.map { store.weights[$0].id }.forEach { store.deleteWeight($0) }
                    }
                    Button("Add Weight", systemImage: "plus.circle") { showAddWeight = true }
                } header: {
                    Text("Weight")
                } footer: {
                    Text(HealthSync.enabled ? "Entries with a heart came from Apple Health." : "Connect Apple Health under Options > Apple Health to import weight automatically.")
                }

                if let steps = health.stepsToday {
                    Section("Activity") {
                        HStack {
                            Label("Steps today", systemImage: "figure.walk")
                            Spacer()
                            Text(steps.formatted()).font(.headline)
                        }
                    }
                }
            }
            .navigationTitle("Body & A1C")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await health.sync() }
            .sheet(isPresented: $showAddWeight) {
                AddWeightSheet { kg in
                    store.addWeight(WeightEntry(date: Date(), kg: kg))
                }
            }
            .sheet(isPresented: $showAddA1C) {
                AddNumberSheet(title: "Add Lab A1C", label: "%", initial: nil, showDate: true) { value in
                    store.addA1C(A1CEntry(date: Date(), value: value))
                } onSaveWithDate: { value, date in
                    store.addA1C(A1CEntry(date: date, value: value))
                }
            }
        }
    }
}

struct AddNumberSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let label: String
    let initial: Double?
    var showDate = false
    let onSave: (Double) -> Void
    var onSaveWithDate: ((Double, Date) -> Void)? = nil
    @State private var text = ""
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    TextField("Value", text: $text)
                        .keyboardType(.decimalPad)
                    Text(label).foregroundStyle(.secondary)
                }
                if showDate {
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let value = Double(text) {
                            if let onSaveWithDate { onSaveWithDate(value, date) } else { onSave(value) }
                        }
                        dismiss()
                    }
                    .disabled(Double(text) == nil)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
