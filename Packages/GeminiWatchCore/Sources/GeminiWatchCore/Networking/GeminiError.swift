import Foundation

public enum GeminiError: Error, LocalizedError, Sendable, Equatable {
    case missingAPIKey
    case emptyMessage
    case invalidURL
    case invalidResponse
    case unauthorized
    case rateLimited
    case serverError(statusCode: Int, message: String?)
    case emptyModelReply
    case decodingFailed
    case networkFailure(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Unesi Gemini API ključ u Postavkama."
        case .emptyMessage:
            return "Poruka ne može biti prazna."
        case .invalidURL:
            return "Neispravna adresa Gemini API-ja."
        case .invalidResponse:
            return "Neočekivan odgovor sa servera."
        case .unauthorized:
            return "Neispravan API ključ. Provjeri ključ u Postavkama."
        case .rateLimited:
            return "Previše zahtjeva. Pokušaj ponovo za par sekundi."
        case let .serverError(statusCode, message):
            if let message, !message.isEmpty {
                return "Greška (\(statusCode)): \(message)"
            }
            return "Greška servera (\(statusCode))."
        case .emptyModelReply:
            return "Gemini nije vratio tekstualni odgovor."
        case .decodingFailed:
            return "Nije moguće pročitati odgovor Gemini API-ja."
        case let .networkFailure(details):
            return "Nema veze s internetom: \(details)"
        }
    }
}
