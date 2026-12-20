//
//  AppearanceMode.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//
import SwiftUI

enum AppearanceMode: Int, CaseIterable {
    case system, light, dark
    
    var name: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil // nil means "let the phone decide"
        case .light: return .light
        case .dark: return .dark
        }
    }
}

