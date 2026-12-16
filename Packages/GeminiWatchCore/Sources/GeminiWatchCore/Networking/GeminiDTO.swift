import Foundation

struct GeminiGenerateContentRequest: Encodable, Sendable {
    let contents: [GeminiRequestContent]
    let systemInstruction: GeminiRequestContent?

    enum CodingKeys: String, CodingKey {
        case contents
        case systemInstruction = "system_instruction"
    }
}

struct GeminiRequestContent: Encodable, Sendable {
    let role: String?
    let parts: [GeminiPart]
}

struct GeminiResponseContent: Decodable, Sendable {
    let role: String?
    let parts: [GeminiPart]?
}

struct GeminiPart: Codable, Sendable {
    let text: String?
}

struct GeminiGenerateContentResponse: Decodable, Sendable {
    let candidates: [GeminiCandidate]?
    let error: GeminiAPIErrorBody?
}

struct GeminiCandidate: Decodable, Sendable {
    let content: GeminiResponseContent?
    let finishReason: String?
}

struct GeminiAPIErrorEnvelope: Decodable, Sendable {
    let error: GeminiAPIErrorBody?
}

struct GeminiAPIErrorBody: Decodable, Sendable {
    let code: Int?
    let message: String?
    let status: String?
}
