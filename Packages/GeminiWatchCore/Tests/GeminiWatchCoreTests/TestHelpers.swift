import Foundation
import GeminiWatchCore

actor MockHTTPClient: HTTPClient {
    private var handler: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    private(set) var capturedRequests: [URLRequest] = []

    init(handler: @escaping @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)) {
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        capturedRequests.append(request)
        return try await handler(request)
    }
}

actor InMemoryChatRepository: ChatRepository {
    private var storage: [UUID: ChatSession] = [:]

    init(initial: [ChatSession] = []) {
        for session in initial {
            storage[session.id] = session
        }
    }

    func loadAll() -> [ChatSession] {
        storage.values.sorted { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    func find(by id: UUID) -> ChatSession? {
        storage[id]
    }

    func save(_ session: ChatSession) throws {
        storage[session.id] = session
    }

    func delete(_ id: UUID) throws {
        storage[id] = nil
    }

    func deleteAll() throws {
        storage.removeAll()
    }
}

final class InMemoryAPIKeyStore: APIKeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private var key: String?

    init(initialKey: String? = nil) {
        self.key = initialKey
    }

    func loadAPIKey() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return key
    }

    func saveAPIKey(_ newKey: String) throws {
        lock.lock()
        defer { lock.unlock() }
        key = newKey
    }

    func clearAPIKey() throws {
        lock.lock()
        defer { lock.unlock() }
        key = nil
    }
}

@MainActor
final class InMemoryPreferencesStore: PreferencesStore {
    var selectedModel: GeminiModel
    var conciseReplies: Bool

    init(selectedModel: GeminiModel = .flash, conciseReplies: Bool = true) {
        self.selectedModel = selectedModel
        self.conciseReplies = conciseReplies
    }
}

actor StubGeminiClient: GeminiClientProtocol {
    private var results: [Result<String, Error>]
    private(set) var receivedHistories: [[ChatMessage]] = []

    init(results: [Result<String, Error>]) {
        self.results = results
    }

    func generateReply(
        for messages: [ChatMessage],
        model: GeminiModel,
        apiKey: String,
        conciseForWatch: Bool
    ) async throws -> String {
        receivedHistories.append(messages)
        guard !results.isEmpty else {
            return "Default stub reply"
        }
        let next = results.removeFirst()
        return try next.get()
    }
}
