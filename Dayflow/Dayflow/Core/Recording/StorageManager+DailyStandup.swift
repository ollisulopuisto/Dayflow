import Foundation
import GRDB
import Sentry

extension StorageManager {
  // MARK: - Daily Standup Methods

  func fetchDailyStandup(forDay standupDay: String) -> DailyStandupEntry? {
    return try? timedRead("fetchDailyStandup(forDay:\(standupDay))") { db in
      guard
        let row = try Row.fetchOne(
          db,
          sql: """
                SELECT standup_day, payload_json, created_at, updated_at
                FROM daily_standup_entries
                WHERE standup_day = ?
            """, arguments: [standupDay])
      else {
        return nil
      }

      return DailyStandupEntry(
        standupDay: row["standup_day"],
        payloadJSON: row["payload_json"],
        createdAt: row["created_at"],
        updatedAt: row["updated_at"]
      )
    }
  }

  func fetchAllDailyStandups(excludingDay: String? = nil) -> [DailyStandupEntry] {
    return
      (try? timedRead("fetchAllDailyStandups") { db in
        let rows: [Row]
        if let excludingDay, !excludingDay.isEmpty {
          rows = try Row.fetchAll(
            db,
            sql: """
                  SELECT standup_day, payload_json, created_at, updated_at
                  FROM daily_standup_entries
                  WHERE standup_day != ?
                  ORDER BY standup_day DESC
              """, arguments: [excludingDay])
        } else {
          rows = try Row.fetchAll(
            db,
            sql: """
                  SELECT standup_day, payload_json, created_at, updated_at
                  FROM daily_standup_entries
                  ORDER BY standup_day DESC
              """)
        }

        return rows.map { row in
          DailyStandupEntry(
            standupDay: row["standup_day"],
            payloadJSON: row["payload_json"],
            createdAt: row["created_at"],
            updatedAt: row["updated_at"]
          )
        }
      }) ?? []
  }

  func saveDailyStandup(forDay standupDay: String, payloadJSON: String) {
    try? timedWrite("saveDailyStandup") { db in
      try db.execute(
        sql: """
              INSERT INTO daily_standup_entries (standup_day, payload_json, updated_at)
              VALUES (?, ?, CURRENT_TIMESTAMP)
              ON CONFLICT(standup_day) DO UPDATE SET
                  payload_json = excluded.payload_json,
                  updated_at = CURRENT_TIMESTAMP
          """, arguments: [standupDay, payloadJSON])
    }
  }
}
