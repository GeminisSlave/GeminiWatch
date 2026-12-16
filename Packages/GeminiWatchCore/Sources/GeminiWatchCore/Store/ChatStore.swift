import Foundation
import Observation

public struct ChatSessionError: Sendable, Equatable {
    public let message: String
    public let isAuthError: Bool

    public init(message: String, isAuthError: Bool = false) {
        self.message = message
        self.isAuthError = isAuthError
    }
}

@MainActor
@Observable
public final class ChatStore {
    public private(set) var sessions: [ChatSession] = []
    public private(set) var isLoading = false
    public private(set) var sendingSessionIDs: Set<UUID> = []
    public private(set) var sessionErrors: [UUID: ChatSessionError] = [:]
    public private(set) var listErrorMessage: String?
    public private(set) var selectedModel: GeminiModel
    public private(set) var conciseReplies: Bool
    public private(set) var hasAPIKey: Bool

    private let repository: any ChatRepository
    private let apiClient: any GeminiClientProtocol
    private let apiKeyStore: any APIKeyStore
    private let preferences: any PreferencesStore
    @ObservationIgnored private var inFlightTasks: [UUID: Task<Void, Never>] = [:]

    public init(
        repository: any ChatRepository = FileChatRepository(),
        apiClient: any GeminiClientProtocol = GeminiAPIClient(),
        apiKeyStore: any APIKeyStore = KeychainAPIKeyStore(),
        preferences: (any PreferencesStore)? = nil
    ) {
        let resolvedPreferences = preferences ?? UserDefaultsPreferencesStore()
        self.repository = repository
        self.apiClient = apiClient
        self.apiKeyStore = apiKeyStore
        self.preferences = resolvedPreferences
        self.selectedModel = resolvedPreferences.selectedModel
        self.conciseReplies = resolvedPreferences.conciseReplies
        self.hasAPIKey = apiKeyStore.loadAPIKey() != nil
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        sessions = await repository.loadAll()
        hasAPIKey = apiKeyStore.loadAPIKey() != nil
    }

    public func session(id: UUID) -> ChatSession? {
        sessions.first { $0.id == id }
    }

    public func isSending(in sessionID: UUID) -> Bool {
        sendingSessionIDs.contains(sessionID)
    }

    public func error(for sessionID: UUID) -> ChatSessionError? {
        sessionErrors[sessionID]
    }

    public func canRetryLastMessage(in sessionID: UUID) -> Bool {
        guard !isSending(in: sessionID),
              let session = session(id: sessionID),
              let last = session.messages.last else {
            return false
        }
        return last.role == .user
    }

    @discardableResult
    public func createChat() async -> ChatSession {
        let newSession = ChatSession(model: selectedModel)
        await persistSession(newSession, errorSessionID: nil)
        return newSession
    }

    public func sendMessage(_ rawText: String, in sessionID: UUID) async {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            sessionErrors[sessionID] = ChatSessionError(
                message: GeminiError.emptyMessage.localizedDescription
            )
            return
        }
        guard !isSending(in: sessionID),
              let existingSession = session(id: sessionID) else {
            return
        }

        let userMessage = ChatMessage(role: .user, text: trimmed)
        let updatedSession = existingSession.appending(userMessage)
        await persistSession(updatedSession, errorSessionID: sessionID)

        await runReplyTask(for: updatedSession)
    }

    public func retryLastMessage(in sessionID: UUID) async {
        guard !isSending(in: sessionID),
              let currentSession = session(id: sessionID),
              currentSession.messages.last?.role == .user else {
            return
        }
        await runReplyTask(for: currentSession)
    }

    public func renameChat(id: UUID, to newTitle: String) async {
        guard let existing = session(id: id) else { return }
        let renamed = existing.renamed(to: newTitle)
        await persistSession(renamed, errorSessionID: id)
    }

    public func deleteChat(id: UUID) async {
        inFlightTasks[id]?.cancel()
        inFlightTasks[id] = nil
        sendingSessionIDs.remove(id)
        sessionErrors[id] = nil

        do {
            try await repository.delete(id)
            sessions = await repository.loadAll()
            listErrorMessage = nil
        } catch {
            listErrorMessage = "Nije moguće obrisati chat: \(error.localizedDescription)"
        }
    }

    public func deleteAllChats() async {
        for task in inFlightTasks.values {
            task.cancel()
        }
        inFlightTasks.removeAll()
        sendingSessionIDs.removeAll()
        sessionErrors.removeAll()

        do {
            try await repository.deleteAll()
            sessions = []
            listErrorMessage = nil
        } catch {
            listErrorMessage = "Nije moguće obrisati chatove: \(error.localizedDescription)"
        }
    }

    public func saveAPIKey(_ rawKey: String) throws {
        let validated = try GeminiAPIClient.validateAPIKey(rawKey)
        try apiKeyStore.saveAPIKey(validated)
        hasAPIKey = true
        for (id, err) in sessionErrors where err.isAuthError {
            sessionErrors[id] = nil
        }
    }

    public func clearAPIKey() throws {
        try apiKeyStore.clearAPIKey()
        hasAPIKey = false
    }

    public func updateModel(_ model: GeminiModel) {
        selectedModel = model
        preferences.selectedModel = model
    }

    public func updateConciseReplies(_ enabled: Bool) {
        conciseReplies = enabled
        preferences.conciseReplies = enabled
    }

    public func clearError(for sessionID: UUID) {
        sessionErrors[sessionID] = nil
    }

    public func clearListError() {
        listErrorMessage = nil
    }

    private func runReplyTask(for sessionSnapshot: ChatSession) async {
        let sessionID = sessionSnapshot.id
        let task = Task { [weak self] in
            guard let self else { return }
            await self.requestGeminiReply(for: sessionSnapshot)
        }
        inFlightTasks[sessionID] = task
        await task.value
        if inFlightTasks[sessionID] == task {
            inFlightTasks[sessionID] = nil
        }
    }

    private func requestGeminiReply(for sessionSnapshot: ChatSession) async {
        let sessionID = sessionSnapshot.id
        guard let apiKey = apiKeyStore.loadAPIKey(), !apiKey.isEmpty else {
            sessionErrors[sessionID] = ChatSessionError(
                message: GeminiError.missingAPIKey.localizedDescription,
                isAuthError: true
            )
            hasAPIKey = false
            return
        }

        sessionErrors[sessionID] = nil
        sendingSessionIDs.insert(sessionID)
        defer { sendingSessionIDs.remove(sessionID) }

        do {
            let replyText = try await apiClient.generateReply(
                for: sessionSnapshot.messages,
                model: selectedModel,
                apiKey: apiKey,
                conciseForWatch: conciseReplies
            )
            guard !Task.isCancelled,
                  let latestSession = session(id: sessionID) else {
                return
            }
            let replyMessage = ChatMessage(role: .model, text: replyText)
            let updated = latestSession
                .withModel(selectedModel, at: replyMessage.createdAt)
                .appending(replyMessage)
            await persistSession(updated, errorSessionID: sessionID)
        } catch is CancellationError {
            return
        } catch let geminiError as GeminiError {
            guard session(id: sessionID) != nil else { return }
            let isAuth = (geminiError == .missingAPIKey || geminiError == .unauthorized)
            sessionErrors[sessionID] = ChatSessionError(
                message: geminiError.localizedDescription,
                isAuthError: isAuth
            )
        } catch {
            guard session(id: sessionID) != nil else { return }
            sessionErrors[sessionID] = ChatSessionError(
                message: error.localizedDescription,
                isAuthError: false
            )
        }
    }

    private func persistSession(_ session: ChatSession, errorSessionID: UUID?) async {
        do {
            try await repository.save(session)
            sessions = await repository.loadAll()
        } catch {
            let message = "Greška pri spremanju chata: \(error.localizedDescription)"
            if let errorSessionID {
                sessionErrors[errorSessionID] = ChatSessionError(message: message)
            } else {
                listErrorMessage = message
            }
        }
    }
}
