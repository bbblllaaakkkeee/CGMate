//
//  StoredConversations.swift
//  CGMate
//
//  Created by Blake K on 7/29/26.
//



import Foundation

struct StoredConversation: Codable {
    let id: UUID
    let title: String
    let createdAt: Date
    let isArchived: Bool
    let messages: [StoredMessage]
    let summary: String?
    let deletedAt: Date?
    
    init(from convo: Conversation) {
        id = convo.id
        title = convo.title
        createdAt = convo.createdAt
        isArchived = convo.isArchived
        messages = convo.messages.map { StoredMessage(from: $0) }
        summary = convo.summary
        deletedAt = convo.deletedAt
    }
    
    func toConversation() -> Conversation {
        Conversation(id: id, title: title, messages: messages.map { $0.toChatMessage() }, createdAt: createdAt, isArchived: isArchived, summary: summary, deletedAt: deletedAt)
    }
}

struct StoredMessage: Codable {
    let text: String
    let isFromUser: Bool
    let date: Date
    let imageData: Data?
    let mealCarbs: Double?
    let mealProtein: Double?
    let mealFat: Double?
    let mealFiber: Double?
    let mealName: String?
    let mealItems: [MealItem]?
    
    init(from message: ChatMessage) {
        text = message.text
        isFromUser = message.isFromUser
        date = message.timestamp
        imageData = message.imageData
        mealCarbs = message.mealCarbs
        mealProtein = message.mealProtein
        mealFat = message.mealFat
        mealFiber = message.mealFiber
        mealName = message.mealName
        mealItems = message.mealItems
    }
    
    func toChatMessage() -> ChatMessage {
        var message = ChatMessage(text: text, isFromUser: isFromUser, imageData: imageData, isThinking: false)
        message.timestamp = date
        message.mealCarbs = mealCarbs
        message.mealProtein = mealProtein
        message.mealFat = mealFat
        message.mealFiber = mealFiber
        message.mealName = mealName
        message.mealItems = mealItems
        return message
    }
}
