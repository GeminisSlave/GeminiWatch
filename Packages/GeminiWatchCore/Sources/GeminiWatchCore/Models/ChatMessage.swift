import Foundation

public enum MessageRole: String, Codable, Sendable, Hashable {
    case user
    case model
}

public struct ChatMessage: Codable, Sendable, Identifiable, Hashable {
    public let id: UUID
    public let role: MessageRole
    public let text: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        role: MessageRole,
        text: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.createdAt = createdAt
    }
}
