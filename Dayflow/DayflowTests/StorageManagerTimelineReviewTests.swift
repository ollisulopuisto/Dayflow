import GRDB
import XCTest

@testable import Dayflow

/// Pins which cards count as unreviewed for a day: the query and the coverage
/// rule themselves, not a copy of them.
final class StorageManagerTimelineReviewTests: XCTestCase {
  private var store: StorageManager!

  private let day = "2001-03-05"
  private var dayStart = 0
  private var batchId: Int64 = 0

  override func setUpWithError() throws {
    store = makeTemporaryStore()
    // A Dayflow day runs from 4 AM to 4 AM in the current time zone.
    let start = Calendar.current.date(
      from: DateComponents(year: 2001, month: 3, day: 5, hour: 4))
    dayStart = Int(try XCTUnwrap(start).timeIntervalSince1970)
    try store.db.write { db in
      try db.execute(
        sql: "INSERT INTO analysis_batches(batch_start_ts, batch_end_ts, status) VALUES (?, ?, 'test')",
        arguments: [dayStart, dayStart + 86400])
      batchId = db.lastInsertedRowID
    }
  }

  /// Times are minutes from the start of the day.
  private func insertCard(
    _ name: String, from start: Int, to end: Int, category: String = "Work", deleted: Int = 0
  ) throws {
    try store.db.write { db in
      try db.execute(
        sql: """
          INSERT INTO timeline_cards(
            batch_id, start, end, start_ts, end_ts, day, title,
            summary, category, subcategory, detailed_summary, metadata, is_deleted
          ) VALUES (?, '', '', ?, ?, ?, ?, '', ?, '', '', '{}', ?)
          """,
        arguments: [
          batchId, dayStart + start * 60, dayStart + end * 60, day, name, category,
          deleted,
        ])
    }
  }

  private func rate(from start: Int, to end: Int) {
    store.applyReviewRating(
      startTs: dayStart + start * 60, endTs: dayStart + end * 60, rating: "focused")
  }

  func testSystemCardsAreNotCountedHoweverTheCategoryIsWritten() throws {
    for (index, category) in ["System", " System ", "SYSTEM", "system", "  sysTEM  "].enumerated() {
      try insertCard("system-\(index)", from: index * 10, to: index * 10 + 10, category: category)
    }
    XCTAssertEqual(store.fetchUnreviewedTimelineCardCount(forDay: day), 0)

    try insertCard("work", from: 60, to: 90)
    try insertCard("personal", from: 90, to: 120, category: "Personal")
    XCTAssertEqual(store.fetchUnreviewedTimelineCardCount(forDay: day), 2)
  }

  func testDeletedCardsAndOtherDaysAreNotCounted() throws {
    try insertCard("deleted", from: 0, to: 30, deleted: 1)
    try insertCard("day-before", from: -30, to: -10)
    try insertCard("day-after", from: 24 * 60, to: 24 * 60 + 30)
    XCTAssertEqual(store.fetchUnreviewedTimelineCardCount(forDay: day), 0)

    try insertCard("last-of-the-day", from: 24 * 60 - 30, to: 24 * 60)
    XCTAssertEqual(store.fetchUnreviewedTimelineCardCount(forDay: day), 1)
  }

  func testCardCountsAsReviewedOnceRatingsCoverEightyPercent() throws {
    try insertCard("card", from: 0, to: 100)

    rate(from: 0, to: 79)
    XCTAssertEqual(store.fetchUnreviewedTimelineCardCount(forDay: day), 1)

    rate(from: 79, to: 80)
    XCTAssertEqual(store.fetchUnreviewedTimelineCardCount(forDay: day), 0)
  }
}
