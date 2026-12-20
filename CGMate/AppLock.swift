//
//  AppLock.swift
//  CGMate
//
//  Optional Face ID / passcode lock and an app switcher privacy cover.
//

import SwiftUI
import LocalAuthentication

@Observable
@MainActor
final class AppLockState {
    static let shared = AppLockState()
    var locked = false
    private var authenticating = false
    var didInitialLock = false

    static var enabled: Bool { UserDefaults.standard.bool(forKey: "appLockEnabled") }

    func authenticate() async {
        guard locked, !authenticating else { return }
        authenticating = true
        defer { authenticating = false }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            locked = false
            return
        }
        do {
            if try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock CGMate") {
                locked = false
            }
        } catch {
            // Stay locked; the Unlock button lets the user try again.
        }
    }
}

struct AppLockModifier: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @State private var state = AppLockState.shared
    @AppStorage("hideInSwitcher") private var hideInSwitcher = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if state.locked || (hideInSwitcher && phase != .active) {
                    cover
                }
            }
            .onChange(of: phase) { _, newPhase in
                if newPhase == .background, AppLockState.enabled { state.locked = true }
                if newPhase == .active, state.locked { Task { await state.authenticate() } }
            }
            .onAppear {
                guard !state.didInitialLock else { return }
                state.didInitialLock = true
                if AppLockState.enabled {
                    state.locked = true
                    Task { await state.authenticate() }
                }
            }
    }

    private var cover: some View {
        ZStack {
            Color(red: 0.04, green: 0.05, blue: 0.1).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.system(size: 44))
                Text("CGMate is locked").font(.headline)
                if state.locked {
                    Button("Unlock") { Task { await state.authenticate() } }
                        .buttonStyle(.borderedProminent)
                }
            }
            .foregroundStyle(.white)
        }
    }
}

extension View {
    func appLockOverlay() -> some View { modifier(AppLockModifier()) }
}
