import Foundation
import GeminiWatchCore
import XCTest

final class GeminiAPIClientTests: XCTestCase {
    func testGenerateReplySendsHeaderAndMultiTurnHistory() async throws {
        let responseJSON = """
        {
          "candidates": [
            {
              "content": {
                "role": "model",
                "parts": [{ "text": "  Pozdrav sa Gemini API-ja!  " }]
              },
              "finishReason": "STOP"
            }
          ]
        }
        """

        let mockHTTP = MockHTTPClient { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(responseJSON.utf8), response)
        }

        let client = GeminiAPIClient(httpClient: mockHTTP)
        let messages = [
            ChatMessage(role: .user, text: "Bok"),
            ChatMessage(role: .model, text: "Bok! Kako mogu pomoći?"),
            ChatMessage(role: .user, text: "Reci jednu zanimljivost.")
        ]

        let reply = try await client.generateReply(
            for: messages,
            model: .flash,
            apiKey: "test-secret-key",
            conciseForWatch: true
        )

        XCTAssertEqual(reply, "Pozdrav sa Gemini API-ja!")

        let captured = await mockHTTP.capturedRequests
        XCTAssertEqual(captured.count, 1)
        let request = try XCTUnwrap(captured.first)
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"
        )
        XCTAssertNil(request.url?.query)
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "test-secret-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")

        let bodyData = try XCTUnwrap(request.httpBody)
        let jsonObject = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let contents = try XCTUnwrap(jsonObject["contents"] as? [[String: Any]])
        XCTAssertEqual(contents.count, 3)
        XCTAssertNotNil(jsonObject["system_instruction"])
    }

    func testGenerateReplyCapsOutgoingContextToMostRecentThirtyMessages() async throws {
        let responseJSON = """
        { "candidates": [{ "content": { "role": "model", "parts": [{ "text": "OK" }] } }] }
        """
        let mockHTTP = MockHTTPClient { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(responseJSON.utf8), response)
        }
        let client = GeminiAPIClient(httpClient: mockHTTP)
        let messages = (1...40).map { ChatMessage(role: .user, text: "Poruka \($0)") }

        _ = try await client.generateReply(
            for: messages,
            model: .flash,
            apiKey: "valid-key",
            conciseForWatch: false
        )

        let request = try XCTUnwrap(await mockHTTP.capturedRequests.first)
        let bodyData = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let contents = try XCTUnwrap(json["contents"] as? [[String: Any]])
        XCTAssertEqual(contents.count, 30)
        XCTAssertNil(json["system_instruction"])
    }

    func testGenerateReplyThrowsOnMissingOrMalformedAPIKey() async {
        let mockHTTP = MockHTTPClient { _ in
            XCTFail("Should not invoke HTTP client when API key is invalid")
            throw GeminiError.invalidResponse
        }
        let client = GeminiAPIClient(httpClient: mockHTTP)

        do {
            _ = try await client.generateReply(
                for: [ChatMessage(role: .user, text: "Test")],
                model: .flash,
                apiKey: "   ",
                conciseForWatch: false
            )
            XCTFail("Expected missingAPIKey error")
        } catch let error as GeminiError {
            XCTAssertEqual(error, .missingAPIKey)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            _ = try await client.generateReply(
                for: [ChatMessage(role: .user, text: "Test")],
                model: .flash,
                apiKey: "bad\nkey",
                conciseForWatch: false
            )
            XCTFail("Expected unauthorized error for key containing newline")
        } catch let error as GeminiError {
            XCTAssertEqual(error, .unauthorized)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testGenerateReplyMapsUnauthorizedAndHTTP400InvalidKey() async {
        let invalidKeyBody = """
        { "error": { "code": 400, "message": "API key not valid. Please pass a valid API key.", "status": "INVALID_ARGUMENT" } }
        """
        let mockHTTP = MockHTTPClient { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 400,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(invalidKeyBody.utf8), response)
        }
        let client = GeminiAPIClient(httpClient: mockHTTP)

        do {
            _ = try await client.generateReply(
                for: [ChatMessage(role: .user, text: "Test")],
                model: .flash,
                apiKey: "bad-key",
                conciseForWatch: true
            )
            XCTFail("Expected unauthorized error")
        } catch let error as GeminiError {
            XCTAssertEqual(error, .unauthorized)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testGenerateReplyMapsRateLimitAndServerError() async {
        let rateLimitHTTP = MockHTTPClient { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }
        let rateLimitClient = GeminiAPIClient(httpClient: rateLimitHTTP)

        do {
            _ = try await rateLimitClient.generateReply(
                for: [ChatMessage(role: .user, text: "Test")],
                model: .pro,
                apiKey: "valid-key",
                conciseForWatch: false
            )
            XCTFail("Expected rateLimited error")
        } catch let error as GeminiError {
            XCTAssertEqual(error, .rateLimited)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let serverErrorBody = """
        { "error": { "code": 503, "message": "Service overloaded" } }
        """
        let serverHTTP = MockHTTPClient { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!
            return (Data(serverErrorBody.utf8), response)
        }
        let serverClient = GeminiAPIClient(httpClient: serverHTTP)

        do {
            _ = try await serverClient.generateReply(
                for: [ChatMessage(role: .user, text: "Test")],
                model: .flash,
                apiKey: "valid-key",
                conciseForWatch: false
            )
            XCTFail("Expected serverError")
        } catch let error as GeminiError {
            XCTAssertEqual(error, .serverError(statusCode: 503, message: "Service overloaded"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testGenerateReplyHandlesSafetyBlockedResponseWithoutParts() async {
        let safetyJSON = """
        {
          "candidates": [
            {
              "content": { "role": "model" },
              "finishReason": "SAFETY"
            }
          ]
        }
        """
        let mockHTTP = MockHTTPClient { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(safetyJSON.utf8), response)
        }
        let client = GeminiAPIClient(httpClient: mockHTTP)

        do {
            _ = try await client.generateReply(
                for: [ChatMessage(role: .user, text: "Test")],
                model: .flash,
                apiKey: "valid-key",
                conciseForWatch: true
            )
            XCTFail("Expected emptyModelReply error")
        } catch let error as GeminiError {
            XCTAssertEqual(error, .emptyModelReply)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testGenerateReplyRethrowsCancellationError() async {
        let mockHTTP = MockHTTPClient { _ in
            throw CancellationError()
        }
        let client = GeminiAPIClient(httpClient: mockHTTP)

        do {
            _ = try await client.generateReply(
                for: [ChatMessage(role: .user, text: "Test")],
                model: .flash,
                apiKey: "valid-key",
                conciseForWatch: true
            )
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
            // Expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
