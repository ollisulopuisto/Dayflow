import XCTest

@testable import Dayflow

final class WeeklyDefaultWeekTests: XCTestCase {
  private let thisWeek = WeeklyDateRange.containing(Date(timeIntervalSince1970: 1_800_000_000))

  private func search(limit: Int = 52, minutesByWeeksBack: [Int: Int]) -> WeeklyDateRange {
    WeeklyDefaultWeek.search(from: thisWeek, searchLimit: limit, requirementMinutes: 900) { range in
      minutesByWeeksBack.first { thisWeek.shifted(byWeeks: -$0.key) == range }?.value ?? 0
    }
  }

  func testPicksTheNewestWeekWithEnoughData() {
    XCTAssertEqual(
      search(minutesByWeeksBack: [1: 899, 2: 900, 3: 2000]), thisWeek.shifted(byWeeks: -2))
  }

  func testFallsBackToTheNewestWeekWithAnyData() {
    XCTAssertEqual(search(minutesByWeeksBack: [1: 30, 2: 40]), thisWeek.shifted(byWeeks: -1))
  }

  func testIgnoresWeeksPastTheSearchLimit() {
    XCTAssertEqual(search(limit: 3, minutesByWeeksBack: [3: 1000]), thisWeek)
    XCTAssertEqual(
      search(limit: 4, minutesByWeeksBack: [3: 1000]), thisWeek.shifted(byWeeks: -3))
  }

  func testStaysOnTheStartWeekWithoutData() {
    let result = WeeklyDefaultWeek.search(
      from: thisWeek, searchLimit: 52, requirementMinutes: 900
    ) { _ in 0 }
    XCTAssertEqual(result, thisWeek)
  }
}
