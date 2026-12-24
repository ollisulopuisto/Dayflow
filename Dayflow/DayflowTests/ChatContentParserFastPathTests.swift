import XCTest

@testable import Dayflow

final class ChatContentParserFastPathTests: XCTestCase {
  func testPlainTextIsOneTextBlock() {
    let blocks = ChatContentParser.blocks(from: "You focused most on Tuesday.")
    XCTAssertEqual(blocks.count, 1)
    guard case .text(_, let content)? = blocks.first else { return XCTFail("expected text") }
    XCTAssertEqual(content, "You focused most on Tuesday.")
  }

  func testChartFenceBecomesAChartBetweenItsTexts() {
    let text = """
      Here:
      ```chart type=bar
      {"title":"Focus","x":["Mon","Tue"],"y":[2,3.5]}
      ```
      Done.
      """
    let blocks = ChatContentParser.blocks(from: text)
    guard blocks.count == 3, case .text(_, let before) = blocks[0],
      case .chart(.bar(let chart)) = blocks[1], case .text(_, let after) = blocks[2]
    else { return XCTFail("expected text, bar chart, text; got \(blocks)") }
    XCTAssertEqual(before.trimmingCharacters(in: .whitespacesAndNewlines), "Here:")
    XCTAssertEqual(chart.title, "Focus")
    XCTAssertEqual(chart.labels, ["Mon", "Tue"])
    XCTAssertEqual(chart.values, [2, 3.5])
    XCTAssertEqual(after.trimmingCharacters(in: .whitespacesAndNewlines), "Done.")
  }

  func testBrokenChartIsShownAsText() {
    let blocks = ChatContentParser.blocks(from: "```chart type=bar\n{}\n```")
    guard blocks.count == 1, case .text(_, let content) = blocks[0] else {
      return XCTFail("expected text")
    }
    XCTAssertTrue(content.contains("{}"))
  }
}
