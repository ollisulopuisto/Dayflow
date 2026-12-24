import XCTest

@testable import Dayflow

extension XCTestCase {
  /// An empty Dayflow database in its own folder, deleted when the test ends. Tests must not
  /// use `StorageManager.shared`: that is the timeline of whoever runs them.
  func makeTemporaryStore() -> StorageManager {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("DayflowTests-\(UUID().uuidString)", isDirectory: true)
    let store = StorageManager(directory: directory)
    addTeardownBlock {
      try? store.db.close()
      try? FileManager.default.removeItem(at: directory)
    }
    return store
  }
}
