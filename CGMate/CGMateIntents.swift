//
//  CGMateIntents.swift
//  CGMate
//
//  Siri and Action button shortcuts that open the Coach.
//

import AppIntents

struct AskCoachIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Coach"
    static let description = IntentDescription("Open the CGMate coach ready for a question.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CoachRouter.send(.focus)
        return .result()
    }
}

struct ReviewNumbersIntent: AppIntent {
    static let title: LocalizedStringResource = "Review My Numbers"
    static let description = IntentDescription("Ask the CGMate coach to analyze your last 14 days.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CoachRouter.send(.ask("Analyze my last 14 days"))
        return .result()
    }
}

struct LogTherapyChangeIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Therapy Change"
    static let description = IntentDescription("Open the CGMate therapy change log.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CoachRouter.send(.changes)
        return .result()
    }
}

struct SnapMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Snap a Meal"
    static let description = IntentDescription("Open a new CGMate message with the camera ready.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "pendingSnapFlag")
        return .result()
    }
}

struct CGMateShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskCoachIntent(),
            phrases: ["Ask coach in \(.applicationName)", "Open \(.applicationName) coach"],
            shortTitle: "Ask Coach",
            systemImageName: "sparkles"
        )
        AppShortcut(
            intent: ReviewNumbersIntent(),
            phrases: ["Review my numbers in \(.applicationName)"],
            shortTitle: "Review Numbers",
            systemImageName: "chart.line.uptrend.xyaxis"
        )
        AppShortcut(
            intent: LogTherapyChangeIntent(),
            phrases: ["Log a therapy change in \(.applicationName)"],
            shortTitle: "Log Change",
            systemImageName: "slider.horizontal.3"
        )
        AppShortcut(
            intent: SnapMealIntent(),
            phrases: ["Log a meal in \(.applicationName)", "Snap a meal in \(.applicationName)"],
            shortTitle: "Snap a Meal",
            systemImageName: "camera.fill"
        )
        AppShortcut(
            intent: GlucoseNowIntent(),
            phrases: ["What's my glucose in \(.applicationName)", "What's my blood sugar in \(.applicationName)", "Check my glucose in \(.applicationName)"],
            shortTitle: "My Glucose",
            systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: TimeInRangeIntent(),
            phrases: ["My time in range in \(.applicationName)", "How am I doing in \(.applicationName)"],
            shortTitle: "Time in Range",
            systemImageName: "target"
        )
        AppShortcut(
            intent: StreakIntent(),
            phrases: ["My streak in \(.applicationName)"],
            shortTitle: "My Streak",
            systemImageName: "flame.fill"
        )
        AppShortcut(
            intent: LastMealResponseIntent(),
            phrases: ["How did my last meal affect my glucose in \(.applicationName)", "My last meal in \(.applicationName)"],
            shortTitle: "Last Meal Response",
            systemImageName: "fork.knife.circle"
        )
        AppShortcut(
            intent: MealHighlightsIntent(),
            phrases: ["Best and worst meals in \(.applicationName)"],
            shortTitle: "Meal Highlights",
            systemImageName: "star.circle"
        )
        AppShortcut(
            intent: LogCarbsIntent(),
            phrases: ["Log carbs in \(.applicationName)"],
            shortTitle: "Log Carbs",
            systemImageName: "fork.knife"
        )
    }
}
