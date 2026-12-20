//
//  TIRGoalRings.swift
//  CGMate
//
//  Concentric goal rings: outer = today, inner = last 7 days.
//

import SwiftUI

struct TIRGoalCard: View {
    @Environment(AppModel.self) private var appModel

    private var today: TIRSnapshot? { appModel.tirToday }
    private var week: TIRSnapshot? { appModel.tirLast7Days }
    private var goal: Int { appModel.tirGoalPercent }

    // Same purple-blue used on the range pills and charts, so the 7-day ring is easy to tell apart from today.
    private let weekColor = Color(red: 0.40, green: 0.45, blue: 0.98)
    
    private func color(_ percent: Int?) -> Color {
        guard let percent else { return .secondary }
        if percent >= goal { return GlucoseZone.inRange.color }
        if percent >= goal - 20 { return .orange }
        return GlucoseZone.low.color
    }

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                ring(progress: Double(today?.percent ?? 0) / 100, color: color(today?.percent), size: 96, width: 11)
                ring(progress: Double(week?.percent ?? 0) / 100, color: weekColor, size: 66, width: 11, gradient: appModel.selectedTheme.gradient)
            }
            .frame(width: 100, height: 100)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: today?.percent)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: week?.percent)

            VStack(alignment: .leading, spacing: 10) {
                legendRow(title: "Today", percent: today?.percent, tint: color(today?.percent))
                legendRow(title: "7 days", percent: week?.percent, tint: weekColor, gradient: appModel.selectedTheme.gradient)

                HStack(spacing: 4) {
                    Image(systemName: "target")
                    Text("Goal \(goal)%")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }

    private func ring(progress: Double, color: Color, size: CGFloat, width: CGFloat, gradient: LinearGradient? = nil) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: width)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(gradient.map { AnyShapeStyle($0) } ?? AnyShapeStyle(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
            // goal tick
            Capsule()
                .fill(.white.opacity(0.85))
                .frame(width: 2, height: width + 2)
                .offset(y: -(width + 2) / 2)
                .frame(width: size, height: size, alignment: .top)
                .rotationEffect(.degrees(Double(goal) / 100 * 360))
        }
        .frame(width: size, height: size)
    }

    private func legendRow(title: String, percent: Int?, tint: Color, gradient: LinearGradient? = nil) -> some View {
        HStack(spacing: 8) {
            Circle().fill(gradient.map { AnyShapeStyle($0) } ?? AnyShapeStyle(tint)).frame(width: 8, height: 8)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(percent.map { "\($0)%" } ?? "--")
                .font(.title3.bold())
                .contentTransition(.numericText())
        }
    }
}
