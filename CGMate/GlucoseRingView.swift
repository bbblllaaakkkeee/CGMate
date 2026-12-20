//
//  GlucoseRingTool.swift
//  CGMate
//
//  Created by Blake K on 8/7/26.
//


import SwiftUI

struct GlucoseRingView: View {
    let value: Int
    let trend: String
    let minutesAgo: String

    var zone: GlucoseZone { .zone(for: value) }
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 10)
            Circle()
                .trim(from: 0, to: drawn ? 0.75 : 0)
                .stroke(
                    LinearGradient(colors: [zone.color.opacity(0.4), zone.color], startPoint: .top, endPoint: .bottom),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: zone.color.opacity(0.6), radius: 8)

            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(GlucoseUnit.string(value))
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text(trend)
                        .font(.system(size: 28, weight: .semibold))
                }
                .foregroundStyle(.white)
                Text(GlucoseUnit.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(minutesAgo)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 220, height: 220)
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: value)
        .onAppear {
            if reduceMotion { drawn = true; return }
            withAnimation(.easeOut(duration: 0.9).delay(0.1)) { drawn = true }
        }
    }
}
