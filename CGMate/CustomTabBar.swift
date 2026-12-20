//
//  CustomTabBar.swift
//  CGMate
//
//  Created by Blake K on 8/7/26.
//



import SwiftUI

enum AppTab: Int, CaseIterable {
    case home, statistics, messages, coach, options

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .statistics: return "chart.bar.fill"
        case .messages: return MiddleTabStyle.current.tabIcon
        case .coach: return "sparkles"
        case .options: return "gearshape.fill"
        }
    }
}

enum TabBarLayout {
    // Floating bar height plus breathing room; scroll views reserve this at the bottom.
    static let clearance: CGFloat = 60
}

struct CustomTabBar: View {
    @Binding var selectedTab: AppTab
    @Environment(AppModel.self) private var appModel
    @AppStorage(MiddleTabStyle.storageKey) private var middleTabStyle: MiddleTabStyle = .actionHub
    @Namespace private var bubbleNamespace

    var body: some View {
        HStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                        selectedTab = tab
                    }
                } label: {
                    ZStack {
                        if selectedTab == tab {
                            Circle()
                                .fill(appModel.selectedTheme.gradient)
                                .matchedGeometryEffect(id: "bubble", in: bubbleNamespace)
                                .frame(width: 48, height: 48)
                                .shadow(color: appModel.selectedTheme.color.opacity(0.5), radius: 8, y: 4)
                        }
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(selectedTab == tab ? .white : .secondary)
                    }
                    .frame(width: 52, height: 52)
                }
                .buttonStyle(.pressable)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 28)
                .fill(Color(red: 0.07, green: 0.08, blue: 0.14))
                .shadow(color: .black.opacity(0.3), radius: 10, y: -2)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .sensoryFeedback(.selection, trigger: selectedTab)
    }
}
