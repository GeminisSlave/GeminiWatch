import Foundation
import GeminiWatchCore
import XCTest

final class ChatSessionTests: XCTestCase {
    func testInitialSessionHasDefaultTitleAndEmptyPreview() {
        let session = ChatSession()

        XCTAssertEqual(session.title, ChatSession.defaultTitle)
        XCTAssertEqual(session.lastMessagePreview, "Nema poruka")
        XCTAssertEqual(session.messageCount, 0)
    }

    func testAppendingFirstUserMessageSetsAutoTitleImmutably() {
        let original = ChatSession()
        let firstMessage = ChatMessage(role: .user, text: "Kakvo je vrijeme danas u Zagrebu?")

        let updated = original.appending(firstMessage)

        XCTAssertEqual(original.messages.count, 0)
        XCTAssertEqual(original.title, ChatSession.defaultTitle)
        XCTAssertEqual(updated.messages.count, 1)
        XCTAssertEqual(updated.title, "Kakvo je vrijeme danas u Zagrebu?")
        XCTAssertEqual(updated.lastMessagePreview, "Kakvo je vrijeme danas u Zagrebu?")
    }

    func testLongFirstMessageTruncatesAutoTitleWithEllipsis() {
        let longText = "Napiši mi detaljan plan treninga za trčanje polumaratona u osam tjedana"
        let title = ChatSession.makeAutoTitle(from: longText)

        XCTAssertTrue(title.hasSuffix("…"))
        XCTAssertLessThanOrEqual(title.count, 37)
    }

    func testPreviewNormalizesNewlinesAndTruncatesLongText() {
        let multiLine = String(repeating: "abc\n", count: 30)
        let session = ChatSession().appending(ChatMessage(role: .model, text: multiLine))

        XCTAssertFalse(session.lastMessagePreview.contains("\n"))
        XCTAssertTrue(session.lastMessagePreview.hasSuffix("…"))
        XCTAssertLessThanOrEqual(session.lastMessagePreview.count, 81)
    }

    func testRenamingWithWhitespaceFallsBackToDefaultTitle() {
        let session = ChatSession(title: "Stari naslov")

        let renamedValid = session.renamed(to: "  Putovanje  ")
        let renamedBlank = session.renamed(to: "   ")

        XCTAssertEqual(renamedValid.title, "Putovanje")
        XCTAssertEqual(renamedBlank.title, ChatSession.defaultTitle)
    }

    func testWithModelReturnsUpdatedCopyWithoutMutatingOriginal() {
        let original = ChatSession(model: .flash)
        let updated = original.withModel(.pro)

        XCTAssertEqual(original.model, .flash)
        XCTAssertEqual(updated.model, .pro)
    }
}
