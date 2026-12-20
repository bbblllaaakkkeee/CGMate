//
//  WatchBridge.swift
//  CGMate
//
//  Sends glucose, colors and settings to the Apple Watch app and complication.
//

import SwiftUI
import WatchConnectivity

final class WatchBridge: NSObject, WCSessionDelegate {
    static let shared = WatchBridge()
    private weak var model: AppModel?
    private var pending: Task<Void, Never>?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func push(from model: AppModel) {
        self.model = model
        send()
    }

    // Setting changes arrive in bursts (color pickers), so wait a moment before sending.
    func repush() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { send() }
        }
    }

    var statusText: String {
        guard WCSession.isSupported() else { return "Watch connectivity isn't available on this device." }
        let session = WCSession.default
        if session.activationState != .activated { return "Connecting..." }
        if !session.isPaired { return "No Apple Watch is paired." }
        if !session.isWatchAppInstalled { return "Paired. Install the CGMate watch app from the Watch app on your iPhone." }
        return "Connected"
    }

    private func send() {
        guard WCSession.isSupported(), let model else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }

        let prefs = ChartPrefs.shared
        var snapshot = WatchSnapshot()
        let cutoff = Date().addingTimeInterval(-12 * 3600)
        snapshot.readings = model.recentEntries
            .filter { $0.date >= cutoff }
            .sorted { $0.date < $1.date }
            .map { WatchReading(t: $0.date.timeIntervalSince1970, v: $0.sgv) }
        snapshot.unitMmol = GlucoseUnit.isMmol
        snapshot.low = GlucoseThresholds.low
        snapshot.high = GlucoseThresholds.high
        snapshot.lowHex = prefs.lowHex
        snapshot.midHex = prefs.midHex
        snapshot.highHex = prefs.highHex
        snapshot.accentHex = model.selectedTheme.color.hexString
        snapshot.tirToday = model.tirToday?.percent ?? 0
        snapshot.tirGoal = model.tirGoalPercent
        snapshot.directRefresh = AlertDefaults.bool("watchDirectRefresh", true)
        snapshot.chartHours = AlertDefaults.int("watchChartHours", 3)
        snapshot.showArrow = AlertDefaults.bool("watchShowArrow", true)
        snapshot.tapRefresh = AlertDefaults.bool("watchTapRefresh", true)
        if snapshot.directRefresh, !model.nightscoutURL.isEmpty {
            snapshot.nsURL = NightscoutClient.normalize(model.nightscoutURL)
            snapshot.nsSecret = model.nightscoutSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        snapshot.updated = Date().timeIntervalSince1970

        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? session.updateApplicationContext(["snapshot": data])
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in WatchBridge.shared.repush() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in WatchBridge.shared.repush() }
    }
}
