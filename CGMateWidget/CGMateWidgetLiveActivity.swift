//
//  CGMateWidgetLiveActivity.swift
//  CGMateWidget
//
//  Live Activity showing today's time in range.
//

import ActivityKit
import WidgetKit
import SwiftUI

// Identical copy of CGMate/TIRActivityAttributes.swift (the app and the widget must both define it).
struct TIRActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var tirPercent: Int
        var goalPercent: Int
        var lowsToday: Int
        var weekPercent: Int
        var readingsToday: Int
        var latestBG: Int
        var trendArrow: String
        var updatedAt: Date
    }

    var dayStart: Date
}

private func tirColor(_ percent: Int, goal: Int) -> Color {
    if percent >= goal { return Color(red: 0.3, green: 0.85, blue: 0.55) }
    if percent >= goal - 20 { return .orange }
    return Color(red: 1.0, green: 0.3, blue: 0.35)
}

private struct TIRRing: View {
    let percent: Int
    let goal: Int
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(.secondary.opacity(0.25), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(Double(percent) / 100, 1))
                .stroke(tirColor(percent, goal: goal), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

private let coachURL = URL(string: "cgmate://coach")!
private let weekTint = Color(red: 0.40, green: 0.45, blue: 0.98)

private func lowsText(_ n: Int) -> String {
    n == 0 ? "No lows" : (n == 1 ? "1 low" : "\(n) lows")
}

struct CGMateWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TIRActivityAttributes.self) { context in
            HStack(spacing: 14) {
                ZStack {
                    TIRRing(percent: context.state.tirPercent, goal: context.state.goalPercent)
                    Text("\(context.state.tirPercent)%")
                        .font(.headline.bold())
                }
                .frame(width: 62, height: 62)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Today in range")
                        .font(.subheadline.weight(.semibold))
                    Text("Goal \(context.state.goalPercent)% · \(lowsText(context.state.lowsToday)) · as of \(context.state.updatedAt, style: .time)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("7 days \(context.state.weekPercent)%")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(weekTint)
                }

                Spacer()

                Link(destination: coachURL) {
                    VStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.title3.bold())
                        Text("Ask Coach")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 56)
                    .background(
                        LinearGradient(colors: [Color(red: 0.40, green: 0.45, blue: 0.98), Color(red: 0.62, green: 0.38, blue: 0.95)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
                }
            }
            .padding(14)
            .activityBackgroundTint(Color(red: 0.04, green: 0.05, blue: 0.1))
            .activitySystemActionForegroundColor(.white)

        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ZStack {
                        TIRRing(percent: context.state.tirPercent, goal: context.state.goalPercent, lineWidth: 6)
                        Text("\(context.state.tirPercent)%").font(.caption.bold())
                    }
                    .frame(width: 48, height: 48)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Link(destination: coachURL) {
                        Label("Ask Coach", systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(weekTint.opacity(0.9), in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Today in range · goal \(context.state.goalPercent)% · \(lowsText(context.state.lowsToday)) · 7 days \(context.state.weekPercent)% · as of \(context.state.updatedAt, style: .time)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                if context.state.latestBG > 0 {
                    Text("\(context.state.latestBG) \(context.state.trendArrow)")
                        .font(.caption.monospacedDigit().bold())
                        .foregroundStyle(tirColor(context.state.tirPercent, goal: context.state.goalPercent))
                } else {
                    Text("\(context.state.tirPercent)%")
                        .font(.caption.bold())
                        .foregroundStyle(tirColor(context.state.tirPercent, goal: context.state.goalPercent))
                }
            } compactTrailing: {
                Text("\(context.state.tirPercent)%")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundStyle(weekTint)
            } minimal: {
                Text(context.state.latestBG > 0 ? "\(context.state.latestBG)" : "\(context.state.tirPercent)")
                    .font(.caption2.monospacedDigit().bold())
                    .foregroundStyle(tirColor(context.state.tirPercent, goal: context.state.goalPercent))
            }
            .keylineTint(tirColor(context.state.tirPercent, goal: context.state.goalPercent))
            .widgetURL(coachURL)
        }
        .supplementalActivityFamilies([])
    }
}
