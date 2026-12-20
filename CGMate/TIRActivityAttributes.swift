//
//  TIRActivityAttributes.swift
//  CGMate
//
//  NOTE: an identical copy of TIRActivityAttributes lives in CGMateWidget/CGMateWidgetLiveActivity.swift.
//  Keep the two in sync (same name, same fields).
//

import Foundation
import ActivityKit

struct TIRActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var tirPercent: Int
        var goalPercent: Int
        var lowsToday: Int
        var weekPercent: Int
        var readingsToday: Int
        var latestBG: Int
        var trendArrow: String
        var updatedAt: Date
    }

    var dayStart: Date
}
