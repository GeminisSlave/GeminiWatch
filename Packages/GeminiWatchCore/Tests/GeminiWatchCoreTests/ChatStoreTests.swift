import Foundation
import GeminiWatchCore
import XCTest

private actor DelayedGeminiClient: GeminiClientProtocol {
    private let delayNanoseconds: UInt64
    private let reply: String

    init(delayNanoseconds: UInt64, reply: String) {
        self.delayNanoseconds = delayNanoseconds
        self.reply = reply
    }

    func generateReply(
        for messages: [ChatMessage],
        model: GeminiModel,
        apiKey: String,
        conciseForWatch: Bool
    ) async throws -> String {
        try await Task.sleep(nanoseconds: delayNanoseconds)
        return reply
    }
}

@MainActor
final class ChatStoreTests: XCTestCase {
    func testCreateAndSendMessageAppendsUserAndModelMessages() async {
        let repo = InMemoryChatRepository()
        let apiClient = StubGeminiClient(results: [.success("Evo kratkog odgovora za sat.")])
        let keyStore = InMemoryAPIKeyStore(initialKey: "valid-key")
        let prefs = InMemoryPreferencesStore(selectedModel: .flash, conciseReplies: true)

        let store = ChatStore(
            repository: repo,
            apiClient: apiClient,
            apiKeyStore: keyStore,
            preferences: prefs
        )

        let created = await store.createChat()
        await store.sendMessage("Što je SwiftUI?", in: created.id)

        let updated = store.session(id: created.id)
        XCTAssertEqual(updated?.messages.count, 2)
        XCTAssertEqual(updated?.messages[0].role, .user)
        XCTAssertEqual(updated?.messages[0].text, "Što je SwiftUI?")
        XCTAssertEqual(updated?.messages[1].role, .model)
        XCTAssertEqual(updated?.messages[1].text, "Evo kratkog odgovora za sat.")
        XCTAssertEqual(updated?.title, "Što je SwiftUI?")
        XCTAssertNil(store.error(for: created.id))
        XCTAssertFalse(store.canRetryLastMessage(in: created.id))
    }

    func testFailedSendKeepsUserMessageIsolatesErrorAndRetriesCleanly() async {
        let repo = InMemoryChatRepository()
        let apiClient = StubGeminiClient(results: [
            .failure(GeminiError.rateLimited),
            .success("Uspjeh iz drugog pokušaja!")
        ])
        let keyStore = InMemoryAPIKeyStore(initialKey: "valid-key")
        let prefs = InMemoryPreferencesStore()

        let store = ChatStore(
            repository: repo,
            apiClient: apiClient,
            apiKeyStore: keyStore,
            preferences: prefs
        )

        let chatA = await store.createChat()
        let chatB = await store.createChat()

        await store.sendMessage("Test poruka", in: chatA.id)

        XCTAssertEqual(store.session(id: chatA.id)?.messages.count, 1)
        XCTAssertEqual(store.error(for: chatA.id)?.message, GeminiError.rateLimited.localizedDescription)
        XCTAssertNil(store.error(for: chatB.id))
        XCTAssertTrue(store.canRetryLastMessage(in: chatA.id))

        await store.retryLastMessage(in: chatA.id)

        let afterRetry = store.session(id: chatA.id)
        XCTAssertEqual(afterRetry?.messages.count, 2)
        XCTAssertEqual(afterRetry?.messages.last?.text, "Uspjeh iz drugog pokušaja!")
        XCTAssertNil(store.error(for: chatA.id))
    }

    func testUnauthorizedErrorMarksAuthErrorAndClearsOnNewAPIKey() async throws {
        let repo = InMemoryChatRepository()
        let apiClient = StubGeminiClient(results: [.failure(GeminiError.unauthorized)])
        let keyStore = InMemoryAPIKeyStore(initialKey: "old-key")
        let store = ChatStore(
            repository: repo,
            apiClient: apiClient,
            apiKeyStore: keyStore,
            preferences: InMemoryPreferencesStore()
        )

        let chat = await store.createChat()
        await store.sendMessage("Bok", in: chat.id)

        XCTAssertEqual(store.error(for: chat.id)?.isAuthError, true)

        try store.saveAPIKey("new-valid-key")
        XCTAssertNil(store.error(for: chat.id))
    }

    func testDeletingChatWhileReplyIsInFlightDoesNotResurrectChat() async {
        let repo = InMemoryChatRepository()
        let delayedClient = DelayedGeminiClient(
            delayNanoseconds: 200_000_000,
            reply: "Zakašnjeli odgovor"
        )
        let store = ChatStore(
            repository: repo,
            apiClient: delayedClient,
            apiKeyStore: InMemoryAPIKeyStore(initialKey: "valid-key"),
            preferences: InMemoryPreferencesStore()
        )

        let chat = await store.createChat()
        let sendTask = Task {
            await store.sendMessage("Poruka prije brisanja", in: chat.id)
        }

        try? await Task.sleep(nanoseconds: 40_000_000)
        await store.deleteChat(id: chat.id)
        await sendTask.value

        XCTAssertNil(store.session(id: chat.id))
        let persisted = await repo.loadAll()
        XCTAssertTrue(persisted.isEmpty)
    }

    func testConcurrentSendsInDifferentChatsBothSucceed() async {
        let repo = InMemoryChatRepository()
        let delayedClient = DelayedGeminiClient(
            delayNanoseconds: 50_000_000,
            reply: "Odgovor"
        )
        let store = ChatStore(
            repository: repo,
            apiClient: delayedClient,
            apiKeyStore: InMemoryAPIKeyStore(initialKey: "valid-key"),
            preferences: InMemoryPreferencesStore()
        )

        let chatA = await store.createChat()
        let chatB = await store.createChat()

        async let sendA: Void = store.sendMessage("Pitanje A", in: chatA.id)
        async let sendB: Void = store.sendMessage("Pitanje B", in: chatB.id)
        _ = await (sendA, sendB)

        XCTAssertEqual(store.session(id: chatA.id)?.messages.count, 2)
        XCTAssertEqual(store.session(id: chatB.id)?.messages.count, 2)
    }

    func testSaveClearAPIKeyAndPreferencesUpdateStoreState() throws {
        let repo = InMemoryChatRepository()
        let apiClient = StubGeminiClient(results: [])
        let keyStore = InMemoryAPIKeyStore(initialKey: nil)
        let prefs = InMemoryPreferencesStore(selectedModel: .flash, conciseReplies: true)

        let store = ChatStore(
            repository: repo,
            apiClient: apiClient,
            apiKeyStore: keyStore,
            preferences: prefs
        )

        XCTAssertFalse(store.hasAPIKey)

        try store.saveAPIKey("  AIzaTestKey123  ")
        XCTAssertTrue(store.hasAPIKey)
        XCTAssertEqual(keyStore.loadAPIKey(), "AIzaTestKey123")

        store.updateModel(.pro)
        store.updateConciseReplies(false)
        XCTAssertEqual(store.selectedModel, .pro)
        XCTAssertEqual(prefs.selectedModel, .pro)
        XCTAssertFalse(store.conciseReplies)
        XCTAssertFalse(prefs.conciseReplies)

        try store.clearAPIKey()
        XCTAssertFalse(store.hasAPIKey)
    }

    func testDeleteChatAndDeleteAllChats() async {
        let s1 = ChatSession(title: "Prvi")
        let s2 = ChatSession(title: "Drugi")
        let repo = InMemoryChatRepository(initial: [s1, s2])
        let store = ChatStore(
            repository: repo,
            apiClient: StubGeminiClient(results: []),
            apiKeyStore: InMemoryAPIKeyStore(initialKey: "k"),
            preferences: InMemoryPreferencesStore()
        )

        await store.load()
        XCTAssertEqual(store.sessions.count, 2)

        await store.deleteChat(id: s1.id)
        XCTAssertEqual(store.sessions.map(\.id), [s2.id])

        await store.deleteAllChats()
        XCTAssertTrue(store.sessions.isEmpty)
    }
}
