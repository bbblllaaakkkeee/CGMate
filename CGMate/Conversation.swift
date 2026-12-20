//
//  Conversation.swift
//  CGMate
//
//  Created by Blake K on 7/29/26.
//



import Foundation

struct Conversation: Identifiable, Equatable {
    let id: UUID
    var title: String
    var messages: [ChatMessage]
    var createdAt: Date
    var isArchived: Bool
    var summary: String?
    var deletedAt: Date?
    
    init(id: UUID = UUID(), title: String = "New Conversation", messages: [ChatMessage] = [], createdAt: Date = Date(), isArchived: Bool = false, summary: String? = nil, deletedAt: Date? = nil) {
        self.id = id
        self.title = title
        self.messages = messages
        self.createdAt = createdAt
        self.isArchived = isArchived
        self.summary = summary
        self.deletedAt = deletedAt
    }
}

struct ChatMessage: Identifiable, Equatable {
    let id: UUID
    var text: String
    let isFromUser: Bool
    var imageData: Data?
    var isThinking: Bool
    var timestamp: Date
    
    // Meal photo analysis result, attached when this message represents a logged meal
    var mealName: String?
    var mealCarbs: Double?
    var mealProtein: Double?
    var mealFat: Double?
    var mealFiber: Double?
    var mealItems: [MealItem]?
    
    init(
        text: String,
        isFromUser: Bool,
        imageData: Data? = nil,
        isThinking: Bool = false,
        mealName: String? = nil,
        mealCarbs: Double? = nil,
        mealProtein: Double? = nil,
        mealFat: Double? = nil,
        mealFiber: Double? = nil,
        mealItems: [MealItem]? = nil
    ) {
        self.id = UUID()
        self.text = text
        self.isFromUser = isFromUser
        self.imageData = imageData
        self.isThinking = isThinking
        self.timestamp = Date()
        self.mealName = mealName
        self.mealCarbs = mealCarbs
        self.mealProtein = mealProtein
        self.mealFat = mealFat
        self.mealFiber = mealFiber
        self.mealItems = mealItems
    }
    
    static func == (lhs: ChatMessage, rhs: ChatMessage) -> Bool {
        lhs.id == rhs.id &&
        lhs.text == rhs.text &&
        lhs.isFromUser == rhs.isFromUser &&
        lhs.isThinking == rhs.isThinking
    }
}
