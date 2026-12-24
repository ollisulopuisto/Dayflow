import XCTest

@testable import Dayflow

@MainActor
final class ChatDraftTests: XCTestCase {
  func testDraftInputPersistsOnChatServiceAcrossViewRecreation() {
    let service = ChatService()

    ChatView(chatService: service).inputText = "Summarize yesterday's work"

    XCTAssertEqual(ChatView(chatService: service).inputText, "Summarize yesterday's work")
  }

  func testClearConversationClearsDraftInput() {
    let service = ChatService()
    service.draftInputText = "Unsent question"

    service.clearConversation()

    XCTAssertEqual(service.draftInputText, "")
  }
}
