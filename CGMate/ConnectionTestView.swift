//
//  ConnectionTestView.swift
//  CGMate
//
//  Created by Blake K on 11/1/26.
//


import SwiftUI

struct ConnectionTestView: View {
    @Environment(AppModel.self) private var appModel
    @State private var result = ""
    @State private var ok: Bool?
    @State private var busy = false

    var body: some View {
        Form {
            Section("Source") {
                LabeledContent("Connected to", value: appModel.selectedSource.label)
                if let last = appModel.recentEntries.map(\.date).max() {
                    LabeledContent("Latest reading", value: last.formatted(date: .abbreviated, time: .shortened))
                }
                LabeledContent("Readings loaded", value: appModel.recentEntries.count.formatted())
            }
            Section {
                Button { Task { await test() } } label: {
                    Label("Test Connection", systemImage: "checkmark.shield")
                }
                Button { Task { await fetch() } } label: {
                    Label("Fetch Readings Now", systemImage: "arrow.triangle.2.circlepath")
                }
            } footer: {
                Text("Test Connection checks that your address and login work, without changing any data. Fetch Readings Now restarts the connection and reloads everything.")
            }
            if busy { Section { ProgressView("Working...") } }
            if !result.isEmpty {
                Section {
                    Label(result, systemImage: ok == true ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(ok == true ? .green : .red)
                }
            }
        }
        .navigationTitle("Connection")
    }

    private func test() async {
        busy = true; result = ""; ok = nil
        defer { busy = false }
        switch appModel.selectedSource {
        case .nightscout:
            let client = NightscoutClient(baseURL: appModel.nightscoutURL, apiSecret: appModel.nightscoutSecret)
            do {
                let latest = try await client.testConnection()
                ok = true
                if let latest {
                    result = "Connected to \(client.baseURL). Newest reading: \(latest.formatted(date: .abbreviated, time: .shortened))."
                } else {
                    result = "Connected to \(client.baseURL), but it has no readings yet."
                }
            } catch {
                ok = false; result = "Connection failed: \(error.localizedDescription)"
            }
        case .tidepool:
            await fetch()
        }
    }

    private func fetch() async {
        busy = true; result = ""; ok = nil
        defer { busy = false }
        let before = appModel.recentEntries.map(\.date).max()
        await appModel.loadData()
        let after = appModel.recentEntries.map(\.date).max()
        if let after, after != before || !appModel.recentEntries.isEmpty {
            ok = true
            result = "Loaded \(appModel.recentEntries.count) readings. Latest: \(after.formatted(date: .omitted, time: .shortened))."
        } else {
            ok = false
            result = "No readings came back. Check your address or login for \(appModel.selectedSource.label)."
        }
    }
}
