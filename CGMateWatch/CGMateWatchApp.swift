//
//  CGMateWatchApp.swift
//  CGMateWatch
//

import SwiftUI
import WatchConnectivity
import WidgetKit

@main
struct CGMateWatchApp: App {
    init() {
        WatchSession.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
        }
    }
}

@MainActor
final class WatchModel: ObservableObject {
    static let shared = WatchModel()
    @Published var snapshot = WatchSnapshot.load()
    private var isRefreshing = false

    func apply(_ incoming: WatchSnapshot) {
        var merged = incoming
        let localNewest = snapshot.readings.last?.t ?? 0
        let incomingNewest = incoming.readings.last?.t ?? 0
        if localNewest > incomingNewest { merged.readings = snapshot.readings }
        merged.updated = max(snapshot.updated, incoming.updated)
        snapshot = merged
        merged.save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func refresh() async {
        guard snapshot.directRefresh, !snapshot.nsURL.isEmpty, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        guard let readings = await WatchNightscout.fetch(url: snapshot.nsURL, secret: snapshot.nsSecret, hours: 12),
              !readings.isEmpty else { return }
        snapshot.readings = readings
        snapshot.updated = Date().timeIntervalSince1970
        snapshot.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

final class WatchSession: NSObject, WCSessionDelegate {
    static let shared = WatchSession()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        handle(session.receivedApplicationContext)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handle(applicationContext)
    }

    private func handle(_ context: [String: Any]) {
        guard let data = context["snapshot"] as? Data,
              let snapshot = try? JSONDecoder().decode(WatchSnapshot.self, from: data) else { return }
        Task { @MainActor in
            WatchModel.shared.apply(snapshot)
        }
    }
}
