//
//  ConversationListView.swift
//  CGMate
//
//  Created by Blake K on 7/29/26.
//



import SwiftUI

enum ConversationFilter: String, CaseIterable {
    case active = "Messages"
    case deleted = "Recently Cleared"
    
    var icon: String {
        switch self {
        case .active: return "message"
        case .deleted: return "trash"
        }
    }
}

struct ConversationListView: View {
    @Environment(AppModel.self) private var appModel
    @Namespace private var zoomNamespace
    @State private var navigationPath = NavigationPath()
    @State private var filterMode: ConversationFilter = .active
    @State private var newChatID: UUID? = nil
    @State private var actionTick = 0

    private func openSnapIfNeeded() {
        guard appModel.pendingSnap else { return }
        appModel.pendingSnap = false
        appModel.pendingCamera = true
        appModel.startNewConversation()
        if let id = appModel.activeConversationID { navigationPath.append(id) }
    }
    
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        return f
    }()
    
    var filteredConversations: [Conversation] {
        switch filterMode {
        case .active:
            return appModel.conversations.filter { $0.deletedAt == nil }
        case .deleted:
            return appModel.conversations.filter { $0.deletedAt != nil }
        }
    }
    
    private func lastActivity(_ convo: Conversation) -> Date {
        convo.messages.last?.timestamp ?? convo.createdAt
    }
    
    func groupedConversations(from source: [Conversation]) -> [(label: String, conversations: [Conversation])] {
        let calendar = Calendar.current
        
        let grouped = Dictionary(grouping: source) { convo -> String in
            let date = lastActivity(convo)
            if calendar.isDateInToday(date) {
                return "Today"
            } else if calendar.isDateInYesterday(date) {
                return "Yesterday"
            } else {
                return Self.dayFormatter.string(from: date)
            }
        }
        
        // Order day-groups by the most recent conversation within each group.
        let order = grouped.keys.sorted { a, b in
            let dateA = grouped[a]?.map { lastActivity($0) }.max() ?? Date.distantPast
            let dateB = grouped[b]?.map { lastActivity($0) }.max() ?? Date.distantPast
            return dateA > dateB
        }
        
        return order.map { key in
            (label: key, conversations: grouped[key]!.sorted { lastActivity($0) > lastActivity($1) })
        }
    }
    
    // New chats zoom from the pencil button; existing chats zoom from their row.
    private func zoomSource(for conversationID: UUID) -> AnyHashable {
        conversationID == newChatID ? AnyHashable("newChatButton") : AnyHashable(conversationID)
    }
    
    var body: some View {
        NavigationStack(path: $navigationPath) {
            let groups = groupedConversations(from: filteredConversations)
            
            List {
                if groups.isEmpty {
                    ContentUnavailableView(
                        filterMode == .active ? "No Conversations" : "No Deleted Chats",
                        systemImage: filterMode.icon
                    )
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(groups, id: \.label) { group in
                        Section(group.label) {
                            ForEach(group.conversations) { convo in
                                NavigationLink(value: convo.id) {
                                    ConversationRow(conversation: convo)
                                }
                                .matchedTransitionSource(id: AnyHashable(convo.id), in: zoomNamespace)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    rowActions(for: convo)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
            .animation(.snappy, value: filteredConversations.map(\.id))
            .sensoryFeedback(.impact(weight: .medium), trigger: actionTick)
            .navigationTitle(filterMode.rawValue)
            .onAppear { openSnapIfNeeded() }
            .onChange(of: appModel.pendingSnap) { _, pending in
                if pending { openSnapIfNeeded() }
            }
            .navigationDestination(for: UUID.self) { conversationID in
                MessagesView(conversationID: conversationID)
                    .navigationTransition(.zoom(sourceID: zoomSource(for: conversationID), in: zoomNamespace))
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(ConversationFilter.allCases, id: \.self) { filter in
                            Button {
                                withAnimation(.snappy) { filterMode = filter }
                            } label: {
                                Label(filter.rawValue, systemImage: filter.icon)
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        startNewConversationAndNavigate()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .matchedTransitionSource(id: AnyHashable("newChatButton"), in: zoomNamespace)
                }
            }
        }
    }
    
    @ViewBuilder
    func rowActions(for convo: Conversation) -> some View {
        switch filterMode {
        case .active:
            Button(role: .destructive) {
                withAnimation(.snappy) {
                    appModel.deleteConversation(convo.id)
                }
                actionTick += 1
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)
        case .deleted:
            Button {
                withAnimation(.snappy) {
                    appModel.restoreConversation(convo.id)
                }
                actionTick += 1
            } label: {
                Label("Restore", systemImage: "arrow.uturn.backward")
            }
            .tint(appModel.selectedTheme.color)
            
            Button(role: .destructive) {
                withAnimation(.snappy) {
                    appModel.permanentlyDeleteConversation(convo.id)
                }
                actionTick += 1
            } label: {
                Label("Delete Forever", systemImage: "trash.fill")
            }
            .tint(.red)
        }
    }
    
    func startNewConversationAndNavigate() {
        appModel.startNewConversation()
        if let newID = appModel.activeConversationID {
            newChatID = newID
            navigationPath.append(newID)
        }
    }
}

struct ConversationRow: View {
    @Environment(AppModel.self) private var appModel
    let conversation: Conversation
    
    private static let startFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        return f
    }()
    
    var lastMessagePreview: String {
        if let last = conversation.messages.last {
            if last.isThinking { return "..." }
            if last.mealCarbs != nil || last.mealItems != nil { return "Meal estimate ready" }
            return last.text.isEmpty ? "Photo" : last.text
        }
        return "New conversation"
    }
    
    var lastMessageDate: Date {
        conversation.messages.last?.timestamp ?? conversation.createdAt
    }
    
    var startDateString: String {
        "Started \(Self.startFormatter.string(from: conversation.createdAt))"
    }
    
    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(appModel.selectedTheme.color.opacity(0.18))
                .frame(width: 44, height: 44)
                .overlay {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .foregroundStyle(appModel.selectedTheme.color)
                }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Text(startDateString)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(conversation.summary ?? lastMessagePreview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            
            Spacer()
            
            Text(lastMessageDate, style: .time)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
