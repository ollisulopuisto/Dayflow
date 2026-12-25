import GRDB
import XCTest

@testable import Dayflow

/// The log of AI calls says how each call went. It must never hold what was sent or answered:
/// that is text from the screen, and it would outlive the activity it came from.
final class LLMCallLogTests: XCTestCase {
  private func record(
    url: String = "https://example.com/v1?key=secret&alt=json", responseBody: String? = "answer"
  ) -> LLMCallDBRecord {
    let context = LLMCallContext(
      batchId: 7, callGroupId: "group", attempt: 1, provider: "gemini", model: "test",
      operation: "transcribe", requestMethod: "POST", requestURL: URL(string: url),
      startedAt: Date())
    let http = LLMHTTPInfo(
      httpStatus: 200, responseHeaders: ["x-usage-input": "10"],
      responseBody: responseBody.map { Data($0.utf8) })
    return LLMLogger.makeRecord(
      ctx: context, http: http, status: .success, latencyMs: 12, error: nil)
  }

  private func rows(_ store: StorageManager) throws -> [Row] {
    try store.db.read { db in try Row.fetchAll(db, sql: "SELECT * FROM llm_calls ORDER BY id") }
  }

  func testACallIsLoggedWithoutPromptAnswerOrKey() throws {
    let store = makeTemporaryStore()
    store.insertLLMCall(record())

    let row = try XCTUnwrap(rows(store).first)
    XCTAssertEqual(row["batch_id"] as Int64?, 7)
    XCTAssertEqual(row["status"] as String?, "success")
    XCTAssertEqual(row["latency_ms"] as Int?, 12)
    XCTAssertEqual(row["http_status"] as Int?, 200)
    for column in ["request_body", "response_body", "request_headers", "response_headers"] {
      XCTAssertNil(row[column] as String?, column)
    }
    let url = try XCTUnwrap(row["request_url"] as String?)
    XCTAssertFalse(url.contains("secret"), url)
    XCTAssertTrue(url.contains("alt=json"), url)
  }

  func testPruningDropsOldRowsAndEveryStoredText() throws {
    let store = makeTemporaryStore()
    store.insertLLMCall(record())
    try store.db.write { db in
      // What earlier versions left behind: a full prompt, a full answer, and an old row.
      try db.execute(
        sql: """
          INSERT INTO llm_calls (created_at, provider, operation, status, request_body, response_body)
          VALUES
            (datetime('now', '-1 day'), 'gemini', 'old', 'success', 'prompt', NULL),
            (datetime('now', '-1 day'), 'gemini', 'old', 'success', NULL, 'answer'),
            (datetime('now', '-30 days'), 'gemini', 'old', 'success', NULL, NULL)
          """)
      // More than one batch of them.
      for _ in 0..<120 {
        try db.execute(
          sql: """
            INSERT INTO llm_calls (provider, operation, status, request_body)
            VALUES ('gemini', 'old', 'failure', 'prompt')
            """)
      }
      try db.execute(
        sql: """
          INSERT INTO analysis_batches (batch_start_ts, batch_end_ts, llm_metadata)
          VALUES (0, 900, '[{"input":"prompt"}]')
          """)
    }

    store.pruneLLMCallLog()

    let left = try rows(store)
    XCTAssertEqual(left.count, 1)
    XCTAssertEqual(left.first?["operation"] as String?, "transcribe")
    let metadata = try store.db.read { db in
      try String.fetchOne(
        db, sql: "SELECT llm_metadata FROM analysis_batches WHERE llm_metadata IS NOT NULL")
    }
    XCTAssertNil(metadata)
  }
}
