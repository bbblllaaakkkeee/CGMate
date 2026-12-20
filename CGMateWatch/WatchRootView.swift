//
//  WatchRootView.swift
//  CGMateWatch
//

import SwiftUI
import Charts

struct WatchRootView: View {
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var model = WatchModel.shared
    @AppStorage("watchChartHoursOverride") private var hoursOverride = 0

    private var snapshot: WatchSnapshot { model.snapshot }
    private var hours: Int { hoursOverride == 0 ? snapshot.chartHours : hoursOverride }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            ScrollView {
                if let latest = snapshot.latest {
                    VStack(spacing: 8) {
                        reading(latest, now: context.date)
                        chart(now: context.date)
                        tirRow
                    }
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "iphone.and.arrow.forward").font(.title2)
                        Text("Open CGMate on your iPhone to sync glucose.")
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 20)
                }
            }
        }
        .task { await model.refresh() }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { Task { await model.refresh() } }
        }
    }

    private func reading(_ latest: WatchReading, now: Date) -> some View {
        let stale = snapshot.isStale(at: now)
        let color = stale ? Color.gray : snapshot.color(for: latest.v)
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(stale ? "--" : snapshot.fmt(latest.v))
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .minimumScaleFactor(0.6)
                if snapshot.showArrow, !stale, let arrow = snapshot.arrowSymbol {
                    Image(systemName: arrow)
                        .font(.title3.bold())
                        .foregroundStyle(color)
                }
            }
            HStack(spacing: 6) {
                Text("\(snapshot.ageMinutes(at: now) ?? 0) min ago")
                if let delta = snapshot.delta, !stale {
                    Text(snapshot.fmtDelta(delta))
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    private func chart(now: Date) -> some View {
        let points = snapshot.recent(hours: hours, at: now)
        return VStack(spacing: 2) {
            Chart {
                RectangleMark(
                    yStart: .value("Low", snapshot.low),
                    yEnd: .value("High", snapshot.high)
                )
                .foregroundStyle(Color(hex: snapshot.midHex).opacity(0.14))

                RuleMark(y: .value("Low", snapshot.low))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .foregroundStyle(Color(hex: snapshot.lowHex).opacity(0.7))
                RuleMark(y: .value("High", snapshot.high))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .foregroundStyle(Color(hex: snapshot.highHex).opacity(0.7))
                ForEach(points, id: \.t) { point in
                    PointMark(
                        x: .value("Time", Date(timeIntervalSince1970: point.t)),
                        y: .value("Glucose", point.v)
                    )
                    .foregroundStyle(snapshot.color(for: point.v))
                    .symbolSize(14)
                }
            }
            .chartYScale(domain: snapshot.yDomain(for: points))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisValueLabel(format: .dateTime.hour())
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 90)
            Text("Last \(hours) h, tap to change")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            let options = [3, 6, 12]
            let index = options.firstIndex(of: hours) ?? 0
            hoursOverride = options[(index + 1) % options.count]
        }
    }

    private var tirRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("In range today").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("\(snapshot.tirToday)%").font(.caption.bold())
            }
            Gauge(value: Double(snapshot.tirToday), in: 0...100) { EmptyView() }
                .gaugeStyle(.linearCapacity)
                .tint(snapshot.tirToday >= snapshot.tirGoal ? Color(hex: snapshot.midHex) : Color(hex: snapshot.accentHex))
        }
        .padding(.top, 4)
    }
}
