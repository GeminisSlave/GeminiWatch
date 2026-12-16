import Foundation

public struct ChatSession: Codable, Sendable, Identifiable, Hashable {
    public static let defaultTitle = "Novi chat"
    private static let maxAutoTitleLength = 36
    private static let maxPreviewLength = 80

    public let id: UUID
    public let title: String
    public let model: GeminiModel
    public let messages: [ChatMessage]
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String = ChatSession.defaultTitle,
        model: GeminiModel = .flash,
        messages: [ChatMessage] = [],
        createdAt: Date = Date(),
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.model = model
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    public var lastMessagePreview: String {
        guard let last = messages.last else {
            return "Nema poruka"
        }
        let cleaned = last.text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if cleaned.count <= Self.maxPreviewLength {
            return cleaned
        }
        let endIndex = cleaned.index(cleaned.startIndex, offsetBy: Self.maxPreviewLength)
        return String(cleaned[..<endIndex]) + "…"
    }

    public var messageCount: Int {
        messages.count
    }

    public func appending(_ message: ChatMessage) -> ChatSession {
        let updatedTitle = resolveTitle(forNewMessage: message)
        return ChatSession(
            id: id,
            title: updatedTitle,
            model: model,
            messages: messages + [message],
            createdAt: createdAt,
            updatedAt: message.createdAt
        )
    }

    public func renamed(to newTitle: String, at timestamp: Date = Date()) -> ChatSession {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeTitle = trimmed.isEmpty ? Self.defaultTitle : trimmed
        return ChatSession(
            id: id,
            title: safeTitle,
            model: model,
            messages: messages,
            createdAt: createdAt,
            updatedAt: timestamp
        )
    }

    public func withModel(_ newModel: GeminiModel, at timestamp: Date = Date()) -> ChatSession {
        ChatSession(
            id: id,
            title: title,
            model: newModel,
            messages: messages,
            createdAt: createdAt,
            updatedAt: timestamp
        )
    }

    private func resolveTitle(forNewMessage message: ChatMessage) -> String {
        guard title == Self.defaultTitle,
              message.role == .user,
              messages.isEmpty else {
            return title
        }
        return Self.makeAutoTitle(from: message.text)
    }

    public static func makeAutoTitle(from text: String) -> String {
        let singleLine = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !singleLine.isEmpty else {
            return defaultTitle
        }

        if singleLine.count <= maxAutoTitleLength {
            return singleLine
        }

        let endIndex = singleLine.index(singleLine.startIndex, offsetBy: maxAutoTitleLength)
        return String(singleLine[..<endIndex]).trimmingCharacters(in: .whitespaces) + "…"
    }
}
