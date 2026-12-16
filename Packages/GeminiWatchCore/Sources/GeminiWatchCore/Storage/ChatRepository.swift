import Foundation
#if canImport(OSLog)
import OSLog
#endif

public protocol ChatRepository: Sendable {
    func loadAll() async -> [ChatSession]
    func find(by id: UUID) async -> ChatSession?
    func save(_ session: ChatSession) async throws
    func delete(_ id: UUID) async throws
    func deleteAll() async throws
}

public actor FileChatRepository: ChatRepository {
    private var cache: [UUID: ChatSession] = [:]
    private var hasLoadedFromDisk = false
    private let fileURL: URL

    #if canImport(OSLog)
    private static let logger = Logger(subsystem: "com.geminiwatch", category: "FileChatRepository")
    #endif

    public init(directory: URL? = nil, filename: String = "gemini_chats.json") {
        let baseDir = directory
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.fileURL = baseDir.appendingPathComponent(filename)
    }

    public func loadAll() -> [ChatSession] {
        ensureLoaded()
        return Self.sortedSessions(from: cache)
    }

    public func find(by id: UUID) -> ChatSession? {
        ensureLoaded()
        return cache[id]
    }

    public func save(_ session: ChatSession) throws {
        ensureLoaded()
        var nextCache = cache
        nextCache[session.id] = session
        try persistToFile(sessions: Self.sortedSessions(from: nextCache))
        cache = nextCache
    }

    public func delete(_ id: UUID) throws {
        ensureLoaded()
        var nextCache = cache
        nextCache[id] = nil
        try persistToFile(sessions: Self.sortedSessions(from: nextCache))
        cache = nextCache
    }

    public func deleteAll() throws {
        ensureLoaded()
        try persistToFile(sessions: [])
        cache.removeAll()
    }

    private func ensureLoaded() {
        guard !hasLoadedFromDisk else { return }
        hasLoadedFromDisk = true
        cache = loadFromDisk()
    }

    private func persistToFile(sessions: [ChatSession]) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        let data = try encoder.encode(sessions)
        #if os(watchOS) || os(iOS)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: fileURL, options: .atomic)
        #endif
    }

    private func loadFromDisk() -> [UUID: ChatSession] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return [:]
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let sessions = try decoder.decode([ChatSession].self, from: data)
            return Dictionary(
                sessions.map { ($0.id, $0) },
                uniquingKeysWith: { existing, candidate in
                    candidate.updatedAt >= existing.updatedAt ? candidate : existing
                }
            )
        } catch {
            backupCorruptedFile(error: error)
            return [:]
        }
    }

    private func backupCorruptedFile(error: Error) {
        let backupURL = fileURL.appendingPathExtension("corrupt")
        try? FileManager.default.removeItem(at: backupURL)
        try? FileManager.default.copyItem(at: fileURL, to: backupURL)
        #if canImport(OSLog)
        Self.logger.error("Failed to decode chat history; backed up corrupt file: \(error.localizedDescription, privacy: .public)")
        #endif
    }

    private static func sortedSessions(from map: [UUID: ChatSession]) -> [ChatSession] {
        map.values.sorted { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
