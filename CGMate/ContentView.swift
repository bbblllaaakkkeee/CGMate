//
//  ContentView.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.



import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var appModel
    @State private var selectedTab: AppTab = .home

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                // A real TabView keeps every tab alive and owns scrolling, so each screen's
                // ScrollView/List gets a proper bottom inset and holds its position.
                // The system tab bar is hidden; CustomTabBar is attached as a bottom safe-area inset.
                TabView(selection: $selectedTab) {
                    HomeView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.home)

                    StatisticsView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.statistics)

                    CoachView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.coach)

                    MiddleTabHubView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.messages)

                    OptionsView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.options)
                }
                .overlay(alignment: .bottom) {
                    if !appModel.isInConversation {
                        CustomTabBar(selectedTab: $selectedTab)
                            .background(
                                Color(red: 0.04, green: 0.05, blue: 0.1)
                                    .ignoresSafeArea(edges: .bottom)
                            )
                            .offset(y: max(0, proxy.safeAreaInsets.bottom - 10))
                    }
                }

                Color(red: 0.04, green: 0.05, blue: 0.1)
                    .frame(height: proxy.safeAreaInsets.top)
                    .ignoresSafeArea(edges: .top)
            }
        }
        .background(Color(red: 0.04, green: 0.05, blue: 0.1).ignoresSafeArea())
        .quickRoutes()
        .onboarding()
        .launchSplash()
        .appLockOverlay()
        .tint(appModel.selectedTheme.color)
        .preferredColorScheme(appModel.selectedAppearance.colorScheme)
        .dynamicTypeSize(appModel.selectedTextSize.dynamicTypeSize)
        .onReceive(NotificationCenter.default.publisher(for: .openDailyRecap)) { _ in
            openRecap()
        }
        .onAppear {
            if RecapRouter.pending { openRecap() }
            if appModel.pendingCoachOpen { selectedTab = .coach }
            if CoachRouter.pending != nil { selectedTab = .coach }
            if appModel.pendingSnap { selectedTab = .messages }
        }
        .onChange(of: appModel.pendingSnap) { _, pending in
            if pending { selectedTab = .messages }
        }
        .onChange(of: appModel.pendingCoachOpen) { _, pending in
            if pending { selectedTab = .coach }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openCoach)) { _ in
            selectedTab = .coach
        }
        .onChange(of: appModel.tabRequest) { _, request in
            if let request {
                selectedTab = request
                appModel.tabRequest = nil
            }
        }
        .onChange(of: selectedTab) { _, newTab in
            // A hidden tab bar must never carry over to another tab.
            if newTab != .messages { appModel.isInConversation = false }
            if newTab == .home || newTab == .statistics || newTab == .coach {
                Task { await appModel.loadDataIfStale() }
            }
        }
    }
    
    // Tapping the daily recap notification lands on Home with the summary card highlighted.
    private func openRecap() {
        RecapRouter.pending = false
        selectedTab = .home
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            appModel.recapHighlight = true
            try? await Task.sleep(for: .seconds(3))
            appModel.recapHighlight = false
        }
    }
}
