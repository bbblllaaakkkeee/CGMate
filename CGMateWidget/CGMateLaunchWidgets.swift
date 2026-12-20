//
//  CGMateLaunchWidgets.swift
//  CGMateWidget
//
//  Lock screen icons: one opens CGMate, one opens a new message with the camera ready.
//

import WidgetKit
import SwiftUI

struct LaunchEntry: TimelineEntry {
    let date = Date()
}

struct LaunchProvider: TimelineProvider {
    func placeholder(in context: Context) -> LaunchEntry { LaunchEntry() }
    func getSnapshot(in context: Context, completion: @escaping (LaunchEntry) -> Void) { completion(LaunchEntry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LaunchEntry>) -> Void) {
        completion(Timeline(entries: [LaunchEntry()], policy: .never))
    }
}

struct LaunchIcon: View {
    let symbol: String

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
        }
    }
}

struct CGMateOpenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CGMateOpenWidget", provider: LaunchProvider()) { _ in
            LaunchIcon(symbol: "drop.fill")
                .widgetURL(URL(string: "cgmate://home"))
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Open CGMate")
        .description("Tap to open CGMate.")
        .supportedFamilies([.accessoryCircular])
        .disfavoredLocations([.carPlay], for: [.accessoryCircular])
    }
}

struct CGMateSnapWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CGMateSnapWidget", provider: LaunchProvider()) { _ in
            LaunchIcon(symbol: "camera.fill")
                .widgetURL(URL(string: "cgmate://snap"))
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Snap a Meal")
        .description("Tap to start a new message with the camera ready.")
        .supportedFamilies([.accessoryCircular])
        .disfavoredLocations([.carPlay], for: [.accessoryCircular])
    }
}
