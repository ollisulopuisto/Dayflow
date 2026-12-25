import Combine
import SwiftUI
import XCTest

@testable import Dayflow

final class TimelineScrollStateTests: XCTestCase {
  func testTheFooterLabelIsToldOnlyWhenItsCoverChanges() {
    let cover = TimelineFooterCover()
    var changes = 0
    let watcher = cover.objectWillChange.sink { changes += 1 }
    defer { watcher.cancel() }

    // What a scroll sends, frame by frame: a gap, a card, the next gap.
    for covered in [false, false, true, true, true, false, false] { cover.update(covered) }

    XCTAssertEqual(changes, 2)
    XCTAssertFalse(cover.isCovered)
  }

  func testTheCardsAreToldOnlyWhenTheBucketChanges() {
    let bucket = TimelineScrollBucket()
    var changes = 0
    let watcher = bucket.objectWillChange.sink { changes += 1 }
    defer { watcher.cancel() }

    // 900 points of scrolling in 10-point frames crosses three 300-point buckets.
    for offset in stride(from: 0, through: 900, by: 10) {
      bucket.move(to: TimelineCardWindow.bucket(layerMinY: CGFloat(-offset)))
    }

    XCTAssertEqual(changes, 3)
    XCTAssertEqual(bucket.value, 3)
  }

  /// The point of both objects: the view that owns them is not evaluated again, only the part
  /// that observes them.
  @MainActor
  func testScrollingLeavesTheSurroundingViewAlone() {
    let bucket = TimelineScrollBucket()
    let cover = TimelineFooterCover()
    let log = EvaluationLog()
    let host = NSHostingView(rootView: ScrollProbe(bucket: bucket, cover: cover, log: log))
    let window = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.borderless],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    defer { window.contentView = nil }
    settle(host)
    XCTAssertEqual(log.buckets.last, 0)
    let outerBefore = log.outer

    bucket.move(to: 2)
    cover.update(true)
    settle(host)

    XCTAssertEqual(log.buckets.last, 2)
    XCTAssertEqual(log.outer, outerBefore)
  }

  @MainActor
  private func settle(_ host: NSView) {
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    host.layoutSubtreeIfNeeded()
  }
}

private final class EvaluationLog {
  private(set) var outer = 0
  private(set) var buckets: [Int] = []

  func countOuter() { outer += 1 }
  func record(bucket: Int) { buckets.append(bucket) }
}

private struct ScrollProbe: View {
  @State var bucket: TimelineScrollBucket
  @State var cover: TimelineFooterCover
  let log: EvaluationLog

  var body: some View {
    let _ = log.countOuter()
    VStack {
      TimelineScrollWindow(bucket: bucket) { value in
        let _ = log.record(bucket: value)
        Text(verbatim: "\(value)")
      }
      Text(verbatim: "label").modifier(HiddenUnderCards(cover: cover))
    }
  }
}

final class TimelineReloadGateTests: XCTestCase {
  func testSilentRefreshWithTheSameCardsCommitsNothing() {
    XCTAssertFalse(TimelineReloadGate.shouldCommit(animate: false, old: ["a|1", "b|2"], new: ["a|1", "b|2"]))
  }

  func testChangedCardsAreCommitted() {
    XCTAssertTrue(TimelineReloadGate.shouldCommit(animate: false, old: ["a|1"], new: ["a|1", "b|2"]))
  }

  func testAnimatedLoadsAlwaysCommit() {
    XCTAssertTrue(TimelineReloadGate.shouldCommit(animate: true, old: ["a|1"], new: ["a|1"]))
  }

  func testEntranceDelayIsCapped() {
    XCTAssertEqual(TimelineReloadGate.entranceDelay(index: 3), 0.09, accuracy: 0.0001)
    XCTAssertEqual(TimelineReloadGate.entranceDelay(index: 100), 0.3, accuracy: 0.0001)
  }
}

final class TimelineActivateReloadTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  func testActivatingRightAfterALoadDoesNotLoadAgain() {
    XCTAssertFalse(TimelineReloadGate.shouldReloadOnActivate(lastLoadStart: now.addingTimeInterval(-0.5), now: now))
  }

  func testActivatingLaterReloads() {
    XCTAssertTrue(TimelineReloadGate.shouldReloadOnActivate(lastLoadStart: now.addingTimeInterval(-30), now: now))
    XCTAssertTrue(TimelineReloadGate.shouldReloadOnActivate(lastLoadStart: nil, now: now))
  }
}
