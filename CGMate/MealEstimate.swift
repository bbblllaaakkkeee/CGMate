//
//  MealEstimate.swift
//  CGMate
//
//  Created by Blake K on 7/29/26.
//
import Foundation
import FoundationModels

@Generable
struct MealEstimate {
    @Guide(description: "Short name of the meal, e.g. 'Grilled chicken with rice'")
    var mealName: String
    @Guide(description: "Estimated carbs in grams")
    var carbs: Double
    @Guide(description: "Estimated protein in grams")
    var protein: Double
    @Guide(description: "Estimated fat in grams")
    var fat: Double
}

