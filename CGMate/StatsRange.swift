//
//  StatsRange.swift
//  CGMate
//
//  Created by Blake K on 7/30/26.
//


import Foundation

enum StatsRange: Int, CaseIterable {
    case oneDay = 1
    case threeDays = 3
    case sevenDays = 7
    case fourteenDays = 14
    case thirtyDays = 30
    case sixtyDays = 60
    case ninetyDays = 90
    
    var label: String {
        switch self {
        case .oneDay: return "1 Day"
        case .threeDays: return "3 Days"
        case .sevenDays: return "7 Days"
        case .fourteenDays: return "14 Days"
        case .thirtyDays: return "30 Days"
        case .sixtyDays: return "60 Days"
        case .ninetyDays: return "90 Days"
        }
    }
    
    var shortLabel: String {
        switch self {
        case .oneDay: return "1D"
        case .threeDays: return "3D"
        case .sevenDays: return "7D"
        case .fourteenDays: return "14D"
        case .thirtyDays: return "30D"
        case .sixtyDays: return "60D"
        case .ninetyDays: return "90D"
        }
    }
}
