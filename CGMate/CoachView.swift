//
//  CoachView.swift
//  CGMate
//
//  Therapy coach: data-grounded chat, therapy change log with before/after, and event tags.
//

import SwiftUI

enum CoachContext {
    static let instructions = """
    You are a diabetes data coach inside a CGM app. Use only the data provided. Look for repeatable patterns by time of day, not single events. Suggest at most one or two specific, conservative adjustments, such as a basal change of about 10 percent in one time block, or a carb ratio or sensitivity change of about 10 percent, and name the data that supports each. Say how long to observe (3 to 7 days) and what result would show it worked. If lows are frequent or severe, prioritize reducing insulin before any other change. Make one change at a time and take recently logged therapy changes into account. Days tagged as illness, exercise, site change, stress or alcohol are unusual, so never base a change on those days alone. Never give a dose for a specific meal. State plainly that the user must confirm changes with their care team before applying them and that this app cannot change the pump. If the data is too thin, say what is missing. Be concise: under 180 words, plain text.
    """

    static func outcome(for change: TherapyChange, entries: [GlucoseEntry]) -> ChangeOutcome {
        let before = entries.filter { $0.date < change.date && $0.date >= change.date.addingTimeInterval(-7 * 86_400) }
        let after = entries.filter { $0.date >= change.date }
        func tir(_ list: [GlucoseEntry], minReadings: Int) -> Int? {
            guard list.count >= minReadings else { return nil }
            let good = list.filter { GlucoseZone.zone(for: $0.sgv) == .inRange }.count
            return Int((Double(good) / Double(list.count) * 100).rounded())
        }
        let days = max(0, Int(Date().timeIntervalSince(change.date) / 86_400))
        return ChangeOutcome(before: tir(before, minReadings: 288), after: tir(after, minReadings: 144), daysSince: days)
    }

    @MainActor
    static func build(appModel: AppModel, changes: [TherapyChange], events: [HealthEvent]) -> String {
        let calendar = Calendar.current
        let cutoff = Date().addingTimeInterval(-14 * 86_400)
        let entries = appModel.recentEntries.filter { $0.date >= cutoff }
        var out = ""
        if let profile = appModel.pumpProfile {
            out += "Pump profile:\n\(profile.summary)\n\n"
        } else {
            out += "Pump profile: not available.\n\n"
        }
        guard entries.count > 50 else {
            return out + "CGM data: not enough readings loaded yet. Ask the user to pull to refresh on the Statistics tab.\n"
        }

        let first = entries.map(\.date).min() ?? Date()
        let spanDays = max(1, Int((Date().timeIntervalSince(first) / 86_400).rounded()))
        let count = entries.count
        let avg = entries.map(\.sgv).reduce(0, +) / count
        let lowPct = entries.filter { $0.sgv < GlucoseThresholds.low }.count * 100 / count
        let highPct = entries.filter { $0.sgv > GlucoseThresholds.high }.count * 100 / count
        out += "CGM data, last \(spanDays) days: average \(avg) mg/dL, \(100 - lowPct - highPct)% in range, \(lowPct)% low, \(highPct)% high.\n"

        let blocks: [(String, ClosedRange<Int>)] = [
            ("12a-4a", 0...3), ("4a-8a", 4...7), ("8a-12p", 8...11),
            ("12p-5p", 12...16), ("5p-9p", 17...20), ("9p-12a", 21...23)
        ]
        for (name, hours) in blocks {
            let slice = entries.filter { hours.contains(calendar.component(.hour, from: $0.date)) }
            guard !slice.isEmpty else { continue }
            let blockAvg = slice.map(\.sgv).reduce(0, +) / slice.count
            let lows = slice.filter { $0.sgv < GlucoseThresholds.low }.count * 100 / slice.count
            let highs = slice.filter { $0.sgv > GlucoseThresholds.high }.count * 100 / slice.count
            out += "\(name): average \(blockAvg), \(lows)% low, \(highs)% high.\n"
        }

        let lowReadings = entries.filter { $0.sgv < GlucoseThresholds.low }.sorted { $0.date < $1.date }
        var episodes: [Date] = []
        for reading in lowReadings {
            if let last = episodes.last, reading.date.timeIntervalSince(last) < 30 * 60 { continue }
            episodes.append(reading.date)
        }
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "EEE h a"
        out += "Low episodes: \(episodes.count)"
        if !episodes.isEmpty {
            out += " (\(episodes.suffix(10).map { timeFormatter.string(from: $0) }.joined(separator: ", ")))"
        }
        out += ".\n"

        let impacts = includeMeals ? MealImpact.compute(entries: entries, treatments: appModel.recentTreatments.filter { $0.date >= cutoff }) : []
        for (name, hours) in [("Breakfast-time meals", 5...10), ("Lunch-time meals", 11...15), ("Dinner-time meals", 16...22)] {
            let slice = impacts.filter { hours.contains(calendar.component(.hour, from: $0.date)) }
            guard !slice.isEmpty else { continue }
            let rise = slice.map(\.rise).reduce(0, +) / slice.count
            let carbs = Int(slice.map(\.carbs).reduce(0, +) / Double(slice.count))
            out += "\(name): \(slice.count) meals, average \(carbs)g carbs, average rise \(rise) mg/dL.\n"
        }

        let recentEvents = includeEvents ? events.filter { $0.date >= cutoff } : []
        if !recentEvents.isEmpty {
            out += "\nTagged events (unusual days):\n"
            for event in recentEvents.prefix(10) {
                let note = event.note.isEmpty ? "" : ": \(event.note)"
                out += "- \(event.date.formatted(date: .abbreviated, time: .shortened)) \(event.kind)\(note)\n"
            }
        }

        if !changes.isEmpty {
            out += "\nLogged therapy changes (newest first):\n"
            for change in changes.prefix(5) {
                let result = outcome(for: change, entries: appModel.recentEntries)
                let before = result.before.map { "\($0)%" } ?? "unknown"
                let after = result.after.map { "\($0)%" } ?? "unknown"
                out += "- \(change.date.formatted(date: .abbreviated, time: .omitted)) \(change.kind): \(change.detail). Time in range 7 days before: \(before); since: \(after) (\(result.daysSince) days).\n"
            }
        }
        return out
    }
}

struct CoachSession: Identifiable, Codable {
    var id = UUID()
    var title: String
    var createdAt = Date()
    var updatedAt = Date()
    var messages: [CoachMessage] = []
    var deletedAt: Date?
}

@Observable
@MainActor
final class CoachModel {
    var sessions: [CoachSession] = []
    var activeSessionID: UUID?
    var changes: [TherapyChange] = []
    var events: [HealthEvent] = []
    var isThinking = false

    private let sessionsKey = "coachSessions"
    private let legacyMessagesKey = "coachMessages"

    var activeSession: CoachSession? {
        guard let activeSessionID else { return sessions.first(where: { $0.deletedAt == nil }) }
        return sessions.first(where: { $0.id == activeSessionID && $0.deletedAt == nil })
            ?? sessions.first(where: { $0.deletedAt == nil })
    }

    var messages: [CoachMessage] {
        activeSession?.messages ?? []
    }

    var activeSessions: [CoachSession] {
        sessions.filter { $0.deletedAt == nil }.sorted { $0.updatedAt > $1.updatedAt }
    }

    var clearedSessions: [CoachSession] {
        sessions.filter { $0.deletedAt != nil }.sorted { ($0.deletedAt ?? $0.updatedAt) > ($1.deletedAt ?? $1.updatedAt) }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: sessionsKey),
           let saved = try? JSONDecoder().decode([CoachSession].self, from: data)
        {
            sessions = saved
        } else if let legacyData = UserDefaults.standard.data(forKey: legacyMessagesKey),
                  let legacy = try? JSONDecoder().decode([CoachMessage].self, from: legacyData),
                  !legacy.isEmpty
        {
            let firstTitle = legacy.first(where: { $0.isUser })?.text.prefix(40) ?? "Coach Session"
            sessions = [CoachSession(title: String(firstTitle), messages: legacy)]
        }

        if sessions.filter({ $0.deletedAt == nil }).isEmpty {
            let fresh = CoachSession(title: "New Coach Session")
            sessions.insert(fresh, at: 0)
        }
        activeSessionID = sessions.first(where: { $0.deletedAt == nil })?.id
        changes = TherapyStore.loadChanges()
        events = TherapyStore.loadEvents()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(sessions) {
            UserDefaults.standard.set(data, forKey: sessionsKey)
        }
        if let data = try? JSONEncoder().encode(changes) {
            UserDefaults.standard.set(data, forKey: TherapyStore.changesKey)
        }
        if let data = try? JSONEncoder().encode(events) {
            UserDefaults.standard.set(data, forKey: TherapyStore.eventsKey)
        }
    }

    func startNewSession() {
        let fresh = CoachSession(title: "New Coach Session")
        sessions.insert(fresh, at: 0)
        activeSessionID = fresh.id
        save()
    }

    func selectSession(_ id: UUID) {
        activeSessionID = id
    }

    func deleteSession(_ id: UUID) {
        guard let idx = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[idx].deletedAt = Date()
        if activeSessionID == id {
            activeSessionID = sessions.first(where: { $0.deletedAt == nil })?.id
        }
        save()
    }

    func restoreSession(_ id: UUID) {
        guard let idx = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[idx].deletedAt = nil
        activeSessionID = id
        save()
    }

    func permanentlyDeleteSession(_ id: UUID) {
        sessions.removeAll { $0.id == id }
        save()
    }

    func reload() {
        changes = TherapyStore.loadChanges()
        events = TherapyStore.loadEvents()
    }

    func addChange(_ change: TherapyChange) {
        changes.append(change)
        changes.sort { $0.date > $1.date }
        save()
        CoachNotifications.scheduleChangeReview(for: change)
    }

    func deleteChange(_ id: UUID) {
        changes.removeAll { $0.id == id }
        save()
        CoachNotifications.cancelChangeReview(id: id)
    }

    func addEvent(_ event: HealthEvent) {
        events.append(event)
        events.sort { $0.date > $1.date }
        save()
    }

    func deleteEvent(_ id: UUID) {
        events.removeAll { $0.id == id }
        save()
    }

    func clearChat() {
        guard let id = activeSession?.id,
              let idx = sessions.firstIndex(where: { $0.id == id })
        else { return }
        sessions[idx].messages = []
        sessions[idx].updatedAt = Date()
        save()
    }

    func send(_ text: String, appModel: AppModel) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }

        if activeSession == nil {
            startNewSession()
        }
        guard let targetID = activeSession?.id,
              let idx = sessions.firstIndex(where: { $0.id == targetID })
        else { return }

        let history = sessions[idx].messages.suffix(6).map { ($0.isUser ? "User: " : "Coach: ") + $0.text }.joined(separator: "\n")
        if sessions[idx].messages.isEmpty {
            sessions[idx].title = String(trimmed.prefix(42))
        }
        sessions[idx].messages.append(CoachMessage(isUser: true, text: trimmed))
        sessions[idx].updatedAt = Date()
        isThinking = true
        save()

        await appModel.loadDataIfStale(maxAge: 300)
        let prompt = """
        \(CoachContext.build(appModel: appModel, changes: changes, events: events))

        Recent conversation:
        \(history.isEmpty ? "(none)" : history)

        User: \(trimmed)
        """
        do {
            let reply = try await appModel.respondUsingSelectedProvider(instructions: CoachContext.styledInstructions(), prompt: prompt)
            if let currentIdx = sessions.firstIndex(where: { $0.id == targetID }) {
                sessions[currentIdx].messages.append(CoachMessage(isUser: false, text: reply))
                sessions[currentIdx].updatedAt = Date()
            }
        } catch {
            if let currentIdx = sessions.firstIndex(where: { $0.id == targetID }) {
                sessions[currentIdx].messages.append(CoachMessage(isUser: false, text: "Couldn't reach the coach: \(error.localizedDescription)"))
                sessions[currentIdx].updatedAt = Date()
            }
        }
        isThinking = false
        save()
    }
}

struct CoachView: View {
    @Environment(AppModel.self) private var appModel
    @State private var coach = CoachModel()
    @State private var mode: Mode = .chat
    @State private var input = ""
    @State private var showAddChange = false
    @State private var showAddEvent = false
    @State private var showingSessionList = false
    @State private var showRecentlyClearedSessions = false
    @State private var draftNote = ""
    @State private var dictation = SpeechDictation()
    @State private var dictationPrefix = ""
    @FocusState private var inputFocused: Bool

    enum Mode: String, CaseIterable {
        case chat = "Coach"
        case changes = "Changes"
        case events = "Events"
    }

    private let suggestions = [
        "Analyze my last 14 days",
        "Why am I going low?",
        "Should I change my carb ratio?",
        "Did my last change help?",
        CoachPrompts.weeklyReview
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                switch mode {
                case .chat:
                    if showingSessionList {
                        coachSessionListView
                    } else {
                        chatView
                    }
                case .changes: changesView
                case .events: eventsView
                }
            }
            .navigationTitle(showingSessionList && mode == .chat ? "Coach Sessions" : (coach.activeSession?.title ?? "Coach"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if mode == .chat && !showingSessionList {
                        Button {
                            inputFocused = false
                            withAnimation(.snappy) {
                                showingSessionList = true
                            }
                        } label: {
                            Label("Sessions", systemImage: "chevron.left")
                        }
                    } else {
                        Button {
                            leaveToHome()
                        } label: {
                            Label("Home", systemImage: "chevron.left")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    switch mode {
                    case .chat:
                        HStack(spacing: 12) {
                            Button {
                                coach.startNewSession()
                                withAnimation(.snappy) {
                                    showingSessionList = false
                                }
                            } label: {
                                Image(systemName: "square.and.pencil")
                            }
                            .accessibilityLabel("New Coach Session")

                            if !showingSessionList {
                                Menu {
                                    Button("Clear Chat", systemImage: "trash", role: .destructive) { coach.clearChat() }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                }
                            }
                        }
                    case .changes:
                        Button {
                            draftNote = ""
                            showAddChange = true
                        } label: {
                            Image(systemName: "plus")
                        }
                    case .events:
                        Button {
                            showAddEvent = true
                        } label: {
                            Image(systemName: "plus")
                        }
                    }
                }
            }
            .sheet(isPresented: $showAddChange) {
                AddChangeSheet(note: draftNote) { coach.addChange($0) }
            }
            .sheet(isPresented: $showAddEvent) {
                AddEventSheet { coach.addEvent($0) }
            }
            .sheet(isPresented: $showRecentlyClearedSessions) {
                NavigationStack {
                    List {
                        if coach.clearedSessions.isEmpty {
                            ContentUnavailableView(
                                "No Recently Cleared Sessions",
                                systemImage: "trash",
                                description: Text("Swipe left on a Coach session to move it here.")
                            )
                            .listRowSeparator(.hidden)
                        } else {
                            ForEach(coach.clearedSessions) { session in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(session.title)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(session.messages.count) messages")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                    Button {
                                        withAnimation(.snappy) {
                                            coach.restoreSession(session.id)
                                        }
                                    } label: {
                                        Label("Restore", systemImage: "arrow.uturn.backward")
                                    }
                                    .tint(appModel.selectedTheme.color)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        withAnimation(.snappy) {
                                            coach.permanentlyDeleteSession(session.id)
                                        }
                                    } label: {
                                        Label("Delete Forever", systemImage: "trash.fill")
                                    }
                                    .tint(.red)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .navigationTitle("Recently Cleared")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showRecentlyClearedSessions = false }
                        }
                    }
                }
            }
            .onChange(of: inputFocused) { _, focused in
                appModel.isInConversation = focused
            }
            .onChange(of: mode) { _, _ in
                inputFocused = false
                appModel.isInConversation = false
            }
            .onChange(of: dictation.transcript) { _, text in
                if dictation.isListening { input = dictationPrefix + text }
            }
            .onChange(of: appModel.pendingCoachOpen) { _, pending in
                if pending { consumeRouter() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .openCoach)) { _ in
                consumeRouter()
            }
            .onAppear {
                coach.reload()
                consumeRouter()
            }
            .onDisappear {
                appModel.isInConversation = false
                if dictation.isListening { dictation.stop() }
            }
        }
    }

    private func leaveToHome() {
        inputFocused = false
        if dictation.isListening { dictation.stop() }
        appModel.isInConversation = false
        appModel.tabRequest = .home
    }

    private func consumeRouter() {
        if appModel.pendingCoachOpen {
            appModel.pendingCoachOpen = false
            mode = .chat
            inputFocused = true
        }
        guard let action = CoachRouter.pending else { return }
        CoachRouter.pending = nil
        switch action {
        case .focus:
            mode = .chat
            inputFocused = true
        case .changes:
            mode = .changes
        case .events:
            mode = .events
        case .ask(let text):
            mode = .chat
            send(text)
        }
    }

    private func send(_ text: String) {
        if dictation.isListening { dictation.stop() }
        input = ""
        Task { await coach.send(text, appModel: appModel) }
    }

    private func toggleDictation() {
        if !dictation.isListening {
            dictationPrefix = input.isEmpty ? "" : input + " "
        }
        dictation.toggle()
    }

    // MARK: Chat

    private var coachSessionListView: some View {
        List {
            Section {
                ForEach(coach.activeSessions) { session in
                    Button {
                        coach.selectSession(session.id)
                        withAnimation(.snappy) {
                            showingSessionList = false
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(session.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(session.messages.last?.text ?? "No messages yet")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(session.updatedAt, style: .date)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            withAnimation(.snappy) {
                                coach.deleteSession(session.id)
                            }
                        } label: {
                            Label("Clear", systemImage: "trash")
                        }
                        .tint(.red)
                    }
                }
            } header: {
                HStack {
                    Text("Previous Sessions")
                    Spacer()
                    Button {
                        showRecentlyClearedSessions = true
                    } label: {
                        Label(
                            coach.clearedSessions.isEmpty
                                ? "Recently Cleared"
                                : "Recently Cleared (\(coach.clearedSessions.count))",
                            systemImage: "trash"
                        )
                        .font(.caption.weight(.medium))
                        .textCase(nil)
                    }
                }
            }
        }
        .listStyle(.plain)
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }

    private var chatView: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if coach.messages.isEmpty { intro }
                        ForEach(coach.messages) { message in
                            bubble(message).id(message.id)
                        }
                        if coach.isThinking {
                            TypingDots()
                                .transition(.scale(scale: 0.8, anchor: .leading).combined(with: .opacity))
                        }
                    }
                    .padding()
                    .animation(.spring(response: 0.4, dampingFraction: 0.85), value: coach.messages.count)
                    .animation(.spring(response: 0.4, dampingFraction: 0.85), value: coach.isThinking)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: coach.messages.count) { _, _ in
                    if let last = coach.messages.last?.id {
                        withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                    }
                }
            }
            inputBar
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ask about your patterns and possible therapy changes. The coach reads your last 14 days of CGM data, meals, tagged events and pump profile.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ForEach(suggestions, id: \.self) { suggestion in
                Button(suggestion) { send(suggestion) }
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            }
            Text("Suggestions are not medical advice. CGMate can't change your pump, so confirm any change with your care team, make it on your pump, then log it under Changes to track the results.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }

    @ViewBuilder
    private func bubble(_ message: CoachMessage) -> some View {
        HStack {
            if message.isUser { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 8) {
                Text(LocalizedStringKey(message.text))
                    .textSelection(.enabled)
                if !message.isUser {
                    Button {
                        draftNote = String(message.text.prefix(300))
                        mode = .changes
                        showAddChange = true
                    } label: {
                        Label("Log as therapy change", systemImage: "square.and.pencil")
                            .font(.caption.weight(.semibold))
                    }
                }
            }
            .padding(12)
            .background(
                message.isUser ? AnyShapeStyle(appModel.selectedTheme.gradient) : AnyShapeStyle(Color(.secondarySystemBackground)),
                in: RoundedRectangle(cornerRadius: 18)
            )
            .foregroundStyle(message.isUser ? Color.white : Color.primary)
            if !message.isUser { Spacer(minLength: 40) }
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask about your numbers or a change", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
            Button {
                toggleDictation()
            } label: {
                Image(systemName: dictation.isListening ? "mic.fill" : "mic")
                    .font(.system(size: 22))
                    .foregroundStyle(dictation.isListening ? Color.red : Color.secondary)
                    .frame(width: 32, height: 32)
            }
            Button {
                send(input)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32))
            }
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || coach.isThinking)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, inputFocused ? 8 : TabBarLayout.clearance)
        .background(.bar)
    }

    // MARK: Therapy changes

    private var changesView: some View {
        List {
            if coach.changes.isEmpty {
                ContentUnavailableView(
                    "No changes logged",
                    systemImage: "slider.horizontal.3",
                    description: Text("Log a basal, carb ratio or sensitivity change, then see how your time in range moves afterward. You'll get a reminder a few days later.")
                )
                .listRowSeparator(.hidden)
            }
            ForEach(coach.changes) { change in
                changeRow(change)
            }
            .onDelete { offsets in
                let ids = offsets.map { coach.changes[$0].id }
                ids.forEach { coach.deleteChange($0) }
            }
            if !coach.changes.isEmpty {
                Text("Comparisons use the 7 days before each change and everything since. Changes also appear as dashed lines on the Statistics glucose chart and in the PDF report.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }

    private func changeRow(_ change: TherapyChange) -> some View {
        let result = CoachContext.outcome(for: change, entries: appModel.recentEntries)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(change.kind.uppercased())
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(.secondarySystemBackground), in: Capsule())
                Spacer()
                Text(change.date.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(change.detail)
                .font(.headline)
            if !change.note.isEmpty {
                Text(change.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            HStack(spacing: 6) {
                Text("In range: \(result.before.map { "\($0)%" } ?? "--")")
                Image(systemName: "arrow.right")
                    .font(.caption2)
                Text(result.after.map { "\($0)%" } ?? "--")
                    .fontWeight(.semibold)
                if let before = result.before, let after = result.after {
                    let delta = after - before
                    Text(delta >= 0 ? "+\(delta) pts" : "\(delta) pts")
                        .foregroundStyle(delta >= 0 ? Color.green : Color.red)
                }
                Spacer()
                Text("\(result.daysSince)d since")
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)
        }
        .padding(.vertical, 4)
    }

    // MARK: Events

    private var eventsView: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(HealthEvent.kinds, id: \.self) { kind in
                            Button {
                                coach.addEvent(HealthEvent(date: Date(), kind: kind, note: ""))
                            } label: {
                                Label(kind, systemImage: HealthEvent.icon(for: kind))
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color(.secondarySystemBackground), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .listRowSeparator(.hidden)
            } footer: {
                Text("Tap to tag right now, or use + to pick a date and add a note. The coach treats tagged days as unusual so it doesn't build a therapy change on them.")
            }
            if coach.events.isEmpty {
                ContentUnavailableView("No events tagged", systemImage: "tag")
                    .listRowSeparator(.hidden)
            }
            ForEach(coach.events) { event in
                HStack(spacing: 12) {
                    Image(systemName: HealthEvent.icon(for: event.kind))
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.kind).font(.headline)
                        if !event.note.isEmpty {
                            Text(event.note).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(event.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .onDelete { offsets in
                let ids = offsets.map { coach.events[$0].id }
                ids.forEach { coach.deleteEvent($0) }
            }
        }
        .listStyle(.plain)
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }
}

struct AddChangeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kind = "Carb ratio"
    @State private var detail = ""
    @State private var note: String
    @State private var date = Date()
    let onSave: (TherapyChange) -> Void

    private let kinds = ["Basal", "Carb ratio", "Sensitivity", "Target range", "Other"]

    init(note: String, onSave: @escaping (TherapyChange) -> Void) {
        _note = State(initialValue: note)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $kind) {
                    ForEach(kinds, id: \.self) { Text($0) }
                }
                TextField("What changed? e.g. Breakfast 1:12 to 1:10", text: $detail, axis: .vertical)
                DatePicker("Started", selection: $date, in: ...Date())
                Section("Notes") {
                    TextField("Optional", text: $note, axis: .vertical)
                        .lineLimit(1...6)
                }
                Section {
                    Text("CGMate can't change your pump. Make the change on your pump or with your care team, then log it here to track the results.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Log Change")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(TherapyChange(date: date, kind: kind, detail: detail.trimmingCharacters(in: .whitespacesAndNewlines), note: note))
                        dismiss()
                    }
                    .disabled(detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct AddEventSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kind = "Exercise"
    @State private var date = Date()
    @State private var note = ""
    let onSave: (HealthEvent) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $kind) {
                    ForEach(HealthEvent.kinds, id: \.self) { Text($0) }
                }
                DatePicker("When", selection: $date, in: ...Date())
                TextField("Note (optional)", text: $note, axis: .vertical)
                    .lineLimit(1...4)
            }
            .navigationTitle("Tag Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(HealthEvent(date: date, kind: kind, note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
                        dismiss()
                    }
                }
            }
        }
    }
}
