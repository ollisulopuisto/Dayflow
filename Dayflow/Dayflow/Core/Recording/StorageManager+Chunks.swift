import Foundation
import GRDB
import Sentry

extension StorageManager {
  func updateBatchStatus(batchId: Int64, status: String) {
    // Perform database write asynchronously to avoid blocking caller thread
    dbWriteQueue.async { [weak self] in
      try? self?.timedWrite("updateBatchStatus") { db in
        try db.execute(
          sql: "UPDATE analysis_batches SET status = ? WHERE id = ?", arguments: [status, batchId])
      }
    }
  }

  func markBatchFailed(batchId: Int64, reason: String) {
    // Perform database write asynchronously to avoid blocking caller thread
    dbWriteQueue.async { [weak self] in
      try? self?.timedWrite("markBatchFailed") { db in
        try db.execute(
          sql: "UPDATE analysis_batches SET status = 'failed', reason = ? WHERE id = ?",
          arguments: [reason, batchId])
      }
    }
  }

  /// Helper to get the batch start timestamp for date calculations
  func getBatchStartTimestamp(batchId: Int64) -> Int? {
    return try? db.read { db in
      try Int.fetchOne(
        db,
        sql: """
              SELECT batch_start_ts FROM analysis_batches WHERE id = ?
          """, arguments: [batchId])
    }
  }
}
