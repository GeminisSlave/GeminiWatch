import Foundation

public protocol GeminiClientProtocol: Sendable {
    func generateReply(
        for messages: [ChatMessage],
        model: GeminiModel,
        apiKey: String,
        conciseForWatch: Bool
    ) async throws -> String
}

public struct GeminiAPIClient: GeminiClientProtocol {
    private static let apiHost = "generativelanguage.googleapis.com"
    private static let requestTimeoutSeconds: TimeInterval = 60
    private static let maxContextMessages = 30
    private static let watchSystemPrompt = """
        Odgovaraj jasno, korisno i sažeto jer korisnik čita odgovor na ekranu Apple Watcha. \
        Koristi kratke odlomke i izbjegavaj suvišno markdown formatiranje. \
        Odgovaraj na jeziku na kojem je korisnik pisao.
        """

    private let httpClient: any HTTPClient

    public init(httpClient: any HTTPClient = URLSessionHTTPClient()) {
        self.httpClient = httpClient
    }

    public func generateReply(
        for messages: [ChatMessage],
        model: GeminiModel,
        apiKey: String,
        conciseForWatch: Bool = true
    ) async throws -> String {
        let sanitizedKey = try Self.validateAPIKey(apiKey)
        guard !messages.isEmpty else {
            throw GeminiError.emptyMessage
        }

        let recentMessages = Array(messages.suffix(Self.maxContextMessages))
        let request = try buildRequest(
            messages: recentMessages,
            model: model,
            apiKey: sanitizedKey,
            conciseForWatch: conciseForWatch
        )

        let (data, httpResponse) = try await performRequest(request)
        try validateStatusCode(httpResponse.statusCode, data: data)
        return try extractReplyText(from: data)
    }

    public static func validateAPIKey(_ rawKey: String) throws -> String {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GeminiError.missingAPIKey
        }
        let invalidChars = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        guard trimmed.rangeOfCharacter(from: invalidChars) == nil else {
            throw GeminiError.unauthorized
        }
        return trimmed
    }

    private func buildRequest(
        messages: [ChatMessage],
        model: GeminiModel,
        apiKey: String,
        conciseForWatch: Bool
    ) throws -> URLRequest {
        var components = URLComponents()
        components.scheme = "https"
        components.host = Self.apiHost
        components.path = "/v1beta/models/\(model.rawValue):generateContent"

        guard let url = components.url else {
            throw GeminiError.invalidURL
        }

        let contents = messages.map { message in
            GeminiRequestContent(
                role: message.role.rawValue,
                parts: [GeminiPart(text: message.text)]
            )
        }

        let systemInstruction: GeminiRequestContent? = conciseForWatch
            ? GeminiRequestContent(role: nil, parts: [GeminiPart(text: Self.watchSystemPrompt)])
            : nil

        let payload = GeminiGenerateContentRequest(
            contents: contents,
            systemInstruction: systemInstruction
        )

        var request = URLRequest(url: url, timeoutInterval: Self.requestTimeoutSeconds)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONEncoder().encode(payload)
        return request
    }

    private func performRequest(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            return try await httpClient.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as GeminiError {
            throw error
        } catch {
            throw GeminiError.networkFailure(error.localizedDescription)
        }
    }

    private func validateStatusCode(_ statusCode: Int, data: Data) throws {
        switch statusCode {
        case 200..<300:
            return
        case 401, 403:
            throw GeminiError.unauthorized
        case 429:
            throw GeminiError.rateLimited
        default:
            let apiError = try? JSONDecoder().decode(GeminiAPIErrorEnvelope.self, from: data).error
            if statusCode == 400 && isInvalidAPIKeyError(apiError) {
                throw GeminiError.unauthorized
            }
            throw GeminiError.serverError(statusCode: statusCode, message: apiError?.message)
        }
    }

    private func isInvalidAPIKeyError(_ apiError: GeminiAPIErrorBody?) -> Bool {
        guard let message = apiError?.message?.lowercased() else {
            return false
        }
        return message.contains("api key") || message.contains("api_key")
    }

    private func extractReplyText(from data: Data) throws -> String {
        let decoded: GeminiGenerateContentResponse
        do {
            decoded = try JSONDecoder().decode(GeminiGenerateContentResponse.self, from: data)
        } catch {
            throw GeminiError.decodingFailed
        }

        let text = decoded.candidates?
            .first?
            .content?
            .parts?
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let text, !text.isEmpty else {
            throw GeminiError.emptyModelReply
        }
        return text
    }
}
