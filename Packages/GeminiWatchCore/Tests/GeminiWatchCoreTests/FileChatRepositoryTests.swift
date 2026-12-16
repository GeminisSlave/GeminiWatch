import Foundation
import GeminiWatchCore
import XCTest

final class FileChatRepositoryTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GeminiWatchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectory {
            try? FileManager.default.removeItem(at: tempDirectory)
        }
        try super.tearDownWithError()
    }

    func testPersistsAndReloadsSessionsSortedByUpdatedAtDescending() async throws {
        let olderDate = Date(timeIntervalSince1970: 1_700_000_000)
        let newerDate = Date(timeIntervalSince1970: 1_700_005_000)

        let older = ChatSession(title: "Stariji", createdAt: olderDate, updatedAt: olderDate)
        let newer = ChatSession(
            title: "Noviji",
            messages: [ChatMessage(role: .user, text: "Pozdrav", createdAt: newerDate)],
            createdAt: newerDate,
            updatedAt: newerDate
        )

        let writer = FileChatRepository(directory: tempDirectory, filename: "chats.json")
        try await writer.save(older)
        try await writer.save(newer)

        let reloaded = FileChatRepository(directory: tempDirectory, filename: "chats.json")
        let all = await reloaded.loadAll()

        XCTAssertEqual(all.map(\.id), [newer.id, older.id])
        let loadedNewer = await reloaded.find(by: newer.id)
        XCTAssertEqual(loadedNewer?.messages.first?.text, "Pozdrav")
    }

    func testDeleteAndDeleteAllPersistChanges() async throws {
        let first = ChatSession(title: "Prvi")
        let second = ChatSession(title: "Drugi")

        let repo = FileChatRepository(directory: tempDirectory, filename: "chats.json")
        try await repo.save(first)
        try await repo.save(second)

        try await repo.delete(first.id)
        let afterSingleDelete = await repo.loadAll()
        XCTAssertEqual(afterSingleDelete.map(\.id), [second.id])

        try await repo.deleteAll()
        let reloaded = FileChatRepository(directory: tempDirectory, filename: "chats.json")
        let afterDeleteAll = await reloaded.loadAll()
        XCTAssertTrue(afterDeleteAll.isEmpty)
    }

    func testCorruptFileIsBackedUpAndRepositoryRecoversCleanly() async throws {
        let fileURL = tempDirectory.appendingPathComponent("chats.json")
        try Data("not valid json".utf8).write(to: fileURL)

        let repo = FileChatRepository(directory: tempDirectory, filename: "chats.json")
        let sessions = await repo.loadAll()

        XCTAssertTrue(sessions.isEmpty)
        let backupURL = fileURL.appendingPathExtension("corrupt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.path))
    }

    func testDuplicateIDsOnDiskDeduplicateKeepingNewestWithoutCrashing() async throws {
        let sharedID = UUID()
        let olderDate = Date(timeIntervalSince1970: 1_700_000_000)
        let newerDate = Date(timeIntervalSince1970: 1_700_010_000)

        let duplicates = [
            ChatSession(id: sharedID, title: "Stara verzija", createdAt: olderDate, updatedAt: olderDate),
            ChatSession(id: sharedID, title: "Nova verzija", createdAt: olderDate, updatedAt: newerDate)
        ]

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(duplicates)
        let fileURL = tempDirectory.appendingPathComponent("chats.json")
        try data.write(to: fileURL)

        let repo = FileChatRepository(directory: tempDirectory, filename: "chats.json")
        let loaded = await repo.loadAll()

        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.title, "Nova verzija")
    }
}
