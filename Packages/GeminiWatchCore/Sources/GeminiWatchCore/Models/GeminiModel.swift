import Foundation

public enum GeminiModel: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case flash = "gemini-2.5-flash"
    case flashLite = "gemini-2.5-flash-lite"
    case pro = "gemini-2.5-pro"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .flash:
            return "Gemini 2.5 Flash"
        case .flashLite:
            return "Gemini 2.5 Flash-Lite"
        case .pro:
            return "Gemini 2.5 Pro"
        }
    }

    public var shortName: String {
        switch self {
        case .flash:
            return "2.5 Flash"
        case .flashLite:
            return "2.5 Lite"
        case .pro:
            return "2.5 Pro"
        }
    }
}
