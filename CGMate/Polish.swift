//
//  Polish.swift
//  CGMate
//
//  Shared motion and feel helpers: haptics, press states, skeleton loading, the launch
//  animation, a stale-data banner and an animated empty state. Everything here respects
//  the Reduce Motion setting.
//

import SwiftUI
import UIKit

// MARK: - Haptics

enum Haptics {
    @MainActor static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    @MainActor static func soft() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    @MainActor static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
    @MainActor static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    @MainActor static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

// MARK: - Network

enum NetSession {
    // Shorter timeouts than URLSession.shared so a dead connection fails fast instead of hanging.
    static let fast: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()
}

// MARK: - Press state

struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.95
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

// MARK: - Shimmer and skeletons

struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -0.6

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.28), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: geo.size.width * 0.6)
                        .offset(x: phase * geo.size.width)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                    phase = 1.0
                }
            }
    }
}

extension View {
    func shimmer() -> some View { modifier(Shimmer()) }
}

// A few grey bars of different widths that stand in for text while it loads.
struct SkeletonLines: View {
    var widths: [CGFloat] = [1.0, 0.92, 0.6]
    var height: CGFloat = 11

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(widths.enumerated()), id: \.offset) { _, w in
                    RoundedRectangle(cornerRadius: height / 2)
                        .fill(Color.secondary.opacity(0.22))
                        .frame(width: geo.size.width * w, height: height)
                }
            }
            .shimmer()
        }
        .frame(height: CGFloat(widths.count) * (height + 8))
        .accessibilityLabel("Loading")
    }
}

// MARK: - Typing indicator

struct TypingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 7, height: 7)
                    .scaleEffect(on ? 1 : 0.55)
                    .opacity(on ? 0.9 : 0.35)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 0.55).repeatForever(autoreverses: true).delay(Double(i) * 0.18),
                        value: on
                    )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemBackground), in: Capsule())
        .onAppear { on = true }
        .accessibilityLabel("Thinking")
    }
}

// MARK: - Animated empty state

struct AnimatedEmptyState: View {
    let icon: String
    let title: String
    let message: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var appModel
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(appModel.selectedTheme.color)
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 8)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { appeared = true }
        }
    }
}

// MARK: - Stale / offline banner

struct DataStatusBanner: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let info = status(now: context.date)
            Group {
                if let info {
                    HStack(spacing: 8) {
                        Image(systemName: info.icon)
                        Text(info.text)
                            .font(.footnote.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(info.color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(info.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: info?.text)
        }
    }

    private func status(now: Date) -> (icon: String, text: String, color: Color)? {
        if DemoMode.enabled { return nil }
        if appModel.isLoadingNightscout { return nil }
        if appModel.refreshStatusMessage.hasPrefix("Refresh failed") {
            return ("wifi.exclamationmark", "Can't reach your data source right now. Showing the last readings we have.", .orange)
        }
        if let latest = appModel.stats.latest {
            let minutes = Int(now.timeIntervalSince(latest.date) / 60)
            if minutes >= 20 {
                let text = minutes < 60 ? "\(minutes) minutes" : "\(minutes / 60) hr \(minutes % 60) min"
                return ("clock.badge.exclamationmark", "Last reading was \(text) ago. Pull down to refresh.", .yellow)
            }
        }
        return nil
    }
}

// MARK: - Launch animation

struct LaunchSplashView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = 0.0
    @State private var iconIn = false
    @State private var glow = false
    @State private var statusIndex = 0

    private let statuses = [
        "Waking up",
        "Fetching your readings",
        "Crunching the numbers",
        "Almost there"
    ]

    var body: some View {
        let color = appModel.selectedTheme.color
        ZStack {
            Color(red: 0.04, green: 0.05, blue: 0.1).ignoresSafeArea()

            VStack(spacing: 26) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 8)
                        .frame(width: 130, height: 130)
                    Circle()
                        .trim(from: 0, to: 0.28)
                        .stroke(
                            color,
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .frame(width: 130, height: 130)
                        .rotationEffect(.degrees(spin))
                        .shadow(color: color.opacity(0.6), radius: 8)
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(color)
                        .scaleEffect(iconIn ? (glow ? 1.06 : 1.0) : 0.5)
                        .opacity(iconIn ? 1 : 0)
                        .shadow(color: color.opacity(glow ? 0.7 : 0.2), radius: glow ? 14 : 4)
                }

                VStack(spacing: 6) {
                    Text("CGMate")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(statuses[statusIndex] + "...")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .id(statusIndex)
                        .transition(.opacity)
                }
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { iconIn = true }
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { spin = 360 }
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true).delay(0.5)) { glow = true }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1200))
                if Task.isCancelled { break }
                withAnimation(.easeInOut(duration: 0.3)) {
                    statusIndex = min(statusIndex + 1, statuses.count - 1)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("CGMate is loading your data")
    }
}

// Shows the launch animation on a cold start and again when you return after about six hours away,
// and keeps it up until the first refresh has finished (or a few seconds have passed).
struct LaunchSplashModifier: ViewModifier {
    @Environment(AppModel.self) private var appModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = true
    @State private var leftAt: Date?
    @State private var running = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if visible {
                    LaunchSplashView()
                        .transition(.opacity.combined(with: .scale(scale: 1.05)))
                        .zIndex(100)
                }
            }
            .task { await run() }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background:
                    leftAt = Date()
                case .active:
                    if let leftAt, Date().timeIntervalSince(leftAt) > 6 * 3600, !visible {
                        withAnimation(.easeOut(duration: 0.25)) { visible = true }
                        Task { await run() }
                    }
                    leftAt = nil
                default:
                    break
                }
            }
    }

    @MainActor
    private func run() async {
        guard !running else { return }
        running = true
        defer { running = false }

        let start = Date()
        Task { await appModel.loadDataIfStale() }

        // Always show it long enough to read as intentional.
        try? await Task.sleep(for: .milliseconds(1400))
        // Then wait for the refresh, but never longer than 7 seconds in total.
        while appModel.isLoadingNightscout && Date().timeIntervalSince(start) < 7 {
            try? await Task.sleep(for: .milliseconds(150))
        }
        withAnimation(.easeInOut(duration: 0.45)) { visible = false }
        Haptics.soft()
    }
}

extension View {
    func launchSplash() -> some View { modifier(LaunchSplashModifier()) }
}
