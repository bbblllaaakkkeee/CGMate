//
//  ReportGenerator.swift
//  CGMate
//
//  Builds a two-page PDF summary (stats, time in range, charts, meals, AI insights) you can share with a care team.
//

import SwiftUI
import Charts
import UIKit

struct ReportData {
    var rangeLabel: String
    var generated: Date
    var average: Int
    var timeInRange: Int
    var lowPercent: Int
    var highPercent: Int
    var highest: Int
    var lowest: Int
    var gmi: Double
    var cv: Double
    var carbs: Double
    var insulin: Double
    var hourly: [(hour: Int, average: Int)]
    var points: [GlucoseEntry]
    var impacts: [MealImpact]
    var insights: String
}

enum ReportGenerator {
    @MainActor
    static func makeReport(appModel: AppModel) -> URL? {
        let entries = appModel.stats.rangeEntries
        let total = max(entries.count, 1)
        let low = entries.filter { $0.sgv < GlucoseThresholds.low }.count * 100 / total
        let high = entries.filter { $0.sgv > GlucoseThresholds.high }.count * 100 / total

        let sortedPoints = entries.sorted { $0.date < $1.date }
        let stride = max(1, sortedPoints.count / 1500)
        let thinned = sortedPoints.enumerated().filter { $0.offset % stride == 0 }.map(\.element)

        let data = ReportData(
            rangeLabel: appModel.rangeTitle,
            generated: Date(),
            average: appModel.stats.average,
            timeInRange: appModel.stats.timeInRange,
            lowPercent: low,
            highPercent: high,
            highest: appModel.stats.highest,
            lowest: appModel.stats.lowest,
            gmi: appModel.stats.gmi,
            cv: appModel.stats.cv,
            carbs: appModel.stats.carbs,
            insulin: appModel.stats.insulin,
            hourly: appModel.averageGlucoseByHour,
            points: thinned,
            impacts: MealImpact.compute(entries: appModel.recentEntries, treatments: appModel.stats.rangeTreatments),
            insights: appModel.weeklyInsightsText
        )

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("CGMate-Report-\(formatter.string(from: data.generated)).pdf")

        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }

        var pages: [AnyView] = [AnyView(ReportPageOne(data: data)), AnyView(ReportPageTwo(data: data))]
        let changeRows = TherapyStore.loadChanges().map { ReportChangeRow(change: $0, outcome: CoachContext.outcome(for: $0, entries: appModel.recentEntries)) }
        let taggedEvents = TherapyStore.loadEvents()
        if !changeRows.isEmpty || !taggedEvents.isEmpty {
            pages.append(AnyView(ReportTherapyPage(generated: data.generated, rows: changeRows, events: taggedEvents)))
        }
        let journalRows = MealJournal.shared.entries.prefix(30).map { ReportJournalRow(entry: $0, impact: appModel.journalImpact(for: $0)) }
        if journalRows.contains(where: { $0.impact != nil }) {
            pages.append(AnyView(ReportJournalPage(data: data, rows: journalRows)))
        }
        for page in pages {
            let renderer = ImageRenderer(content: page.environment(\.colorScheme, .light))
            renderer.proposedSize = ProposedViewSize(width: 612, height: 792)
            renderer.render { size, draw in
                context.beginPDFPage(nil)
                context.translateBy(x: (612 - size.width) / 2, y: (792 - size.height) / 2)
                draw(context)
                context.endPDFPage()
            }
        }
        context.closePDF()
        return url
    }
}

private struct ReportHeader: View {
    let data: ReportData
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 22, weight: .bold))
            Text("\(data.rangeLabel) · generated \(data.generated.formatted(date: .abbreviated, time: .shortened))")
                .font(.system(size: 10))
                .foregroundStyle(.gray)
        }
    }
}

private struct ReportStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 9)).foregroundStyle(.gray)
            Text(value).font(.system(size: 15, weight: .bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.gray.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

private struct ReportPageOne: View {
    let data: ReportData
    private let green = Color(red: 0.2, green: 0.7, blue: 0.4)
    private let red = Color(red: 0.9, green: 0.25, blue: 0.3)
    private let purple = Color(red: 0.6, green: 0.35, blue: 0.9)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReportHeader(data: data, title: "CGMate Glucose Report")

            HStack(spacing: 8) {
                ReportStat(title: "Average", value: "\(GlucoseUnit.string(data.average)) \(GlucoseUnit.label)")
                ReportStat(title: "Time in range", value: "\(data.timeInRange)%")
                ReportStat(title: "GMI (est. A1C)", value: String(format: "%.1f%%", data.gmi))
                ReportStat(title: "Variability (CV)", value: String(format: "%.0f%%", data.cv))
            }
            HStack(spacing: 8) {
                ReportStat(title: "Highest", value: GlucoseUnit.string(data.highest))
                ReportStat(title: "Lowest", value: GlucoseUnit.string(data.lowest))
                ReportStat(title: "Total carbs", value: String(format: "%.0f g", data.carbs))
                ReportStat(title: "Total insulin", value: String(format: "%.1f u", data.insulin))
            }

            Text("Time in ranges").font(.system(size: 12, weight: .semibold))
            GeometryReader { geo in
                HStack(spacing: 0) {
                    red.frame(width: geo.size.width * CGFloat(data.lowPercent) / 100)
                    green.frame(width: geo.size.width * CGFloat(data.timeInRange) / 100)
                    purple.frame(width: geo.size.width * CGFloat(data.highPercent) / 100)
                    Spacer(minLength: 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .frame(height: 16)
            HStack(spacing: 14) {
                Text("Low (<\(GlucoseThresholds.low)) \(data.lowPercent)%").foregroundStyle(red)
                Text("In range (\(GlucoseThresholds.low)-\(GlucoseThresholds.high)) \(data.timeInRange)%").foregroundStyle(green)
                Text("High (>\(GlucoseThresholds.high)) \(data.highPercent)%").foregroundStyle(purple)
            }
            .font(.system(size: 9, weight: .medium))

            Text("Glucose trend").font(.system(size: 12, weight: .semibold))
            Chart {
                RuleMark(y: .value("Low", GlucoseThresholds.low)).foregroundStyle(red.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 0.6, dash: [4, 3]))
                RuleMark(y: .value("High", GlucoseThresholds.high)).foregroundStyle(purple.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 0.6, dash: [4, 3]))
                ForEach(data.points) { entry in
                    LineMark(x: .value("Time", entry.date), y: .value("Glucose", entry.sgv))
                        .foregroundStyle(.blue)
                        .lineStyle(StrokeStyle(lineWidth: 0.8))
                }
            }
            .chartYScale(domain: 40...max(260, data.highest + 10))
            .glucoseYAxis()
            .frame(height: 190)

            Text("Average glucose by hour").font(.system(size: 12, weight: .semibold))
            Chart(data.hourly, id: \.hour) { item in
                BarMark(x: .value("Hour", item.hour), y: .value("Average", item.average))
                    .foregroundStyle(.blue.opacity(0.75))
            }
            .frame(height: 140)

            Spacer(minLength: 0)
            Text("Generated by CGMate. For information only; not medical advice.")
                .font(.system(size: 8))
                .foregroundStyle(.gray)
        }
        .padding(36)
        .frame(width: 612, height: 792, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(.black)
    }
}

private struct ReportPageTwo: View {
    let data: ReportData

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReportHeader(data: data, title: "Meals & Insights")

            Text("Meal impact (most recent)").font(.system(size: 12, weight: .semibold))
            if data.impacts.isEmpty {
                Text("No meals with enough surrounding glucose data in this range.")
                    .font(.system(size: 10)).foregroundStyle(.gray)
            } else {
                VStack(spacing: 0) {
                    row(["When", "Carbs", "Insulin", "Before", "Peak", "Rise", "Peak at"], bold: true)
                    ForEach(Array(data.impacts.prefix(16))) { impact in
                        row([
                            impact.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()),
                            "\(Int(impact.carbs)) g",
                            impact.insulin > 0 ? String(format: "%.1f u", impact.insulin) : "-",
                            "\(impact.baseline)",
                            "\(impact.peak)",
                            "\(impact.rise >= 0 ? "+" : "")\(impact.rise)",
                            "\(impact.minutesToPeak) min"
                        ], bold: false)
                    }
                }
            }

            Text("AI insights").font(.system(size: 12, weight: .semibold)).padding(.top, 6)
            Text(data.insights.isEmpty ? "No AI insights generated yet. Tap Generate on the Statistics tab first." : data.insights)
                .font(.system(size: 10))
                .foregroundStyle(data.insights.isEmpty ? .gray : .black)

            Spacer(minLength: 0)
            Text("AI text is a summary of patterns in your data, not medical advice. Review with your care team.")
                .font(.system(size: 8))
                .foregroundStyle(.gray)
        }
        .padding(36)
        .frame(width: 612, height: 792, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(.black)
    }

    private func row(_ cells: [String], bold: Bool) -> some View {
        HStack {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                Text(cell)
                    .font(.system(size: 9, weight: bold ? .bold : .regular))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.gray.opacity(0.25)).frame(height: 0.5) }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ReportJournalRow: Identifiable {
    let id = UUID()
    let entry: JournalEntry
    let impact: MealImpact?
}

private struct ReportJournalPage: View {
    let data: ReportData
    let rows: [ReportJournalRow]

    var body: some View {
        let measured = rows.filter { $0.impact != nil }
        let best = measured.min { $0.impact!.rise < $1.impact!.rise }
        let worst = measured.max { $0.impact!.rise < $1.impact!.rise }
        VStack(alignment: .leading, spacing: 12) {
            ReportHeader(data: data, title: "Meal Journal")

            Text("Best and worst meals").font(.system(size: 12, weight: .semibold))
            if let best, let worst, best.id != worst.id {
                Text("Gentlest rise: \(best.entry.name), \(GlucoseUnit.signed(best.impact!.rise)) \(GlucoseUnit.label)").font(.system(size: 10))
                Text("Biggest spike: \(worst.entry.name), \(GlucoseUnit.signed(worst.impact!.rise)) \(GlucoseUnit.label)").font(.system(size: 10))
            } else {
                Text("Not enough journal meals with glucose data yet.").font(.system(size: 10)).foregroundStyle(.gray)
            }

            Text("Recent journal meals").font(.system(size: 12, weight: .semibold)).padding(.top, 6)
            VStack(spacing: 0) {
                line(["When", "Meal", "Carbs", "Fiber", "Peak", "Rise", "Tags"], bold: true)
                ForEach(Array(rows.prefix(20))) { row in
                    line([
                        row.entry.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()),
                        String(row.entry.name.prefix(22)),
                        "\(Int(row.entry.carbs)) g",
                        (row.entry.fiber ?? 0) > 0 ? "\(Int(row.entry.fiber ?? 0)) g" : "-",
                        row.impact.map { GlucoseUnit.string($0.peak) } ?? "-",
                        row.impact.map { GlucoseUnit.signed($0.rise) } ?? "-",
                        (row.entry.tags ?? []).joined(separator: ", ")
                    ], bold: false)
                }
            }
            Spacer()
        }
        .padding(36)
        .frame(width: 612, height: 792, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
    }

    private func line(_ cells: [String], bold: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(Array(cells.enumerated()), id: \.offset) { index, cell in
                    Text(cell)
                        .font(.system(size: 9, weight: bold ? .semibold : .regular))
                        .lineLimit(1)
                        .frame(width: [74, 130, 44, 44, 44, 44, 110][index], alignment: .leading)
                }
            }
            .padding(.vertical, 3)
            Divider()
        }
    }
}
