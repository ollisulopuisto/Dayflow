import XCTest

@testable import Dayflow

final class IdleCaptureIntervalTests: XCTestCase {
  func testActiveUserGetsBaseInterval() {
    let interval = IdleCaptureInterval.interval(
      baseInterval: 10,
      idleThrottledInterval: 30,
      idleSeconds: 0,
      idleThresholdSeconds: 120
    )
    XCTAssertEqual(interval, 10)
  }

  func testBelowThresholdStaysAtBaseInterval() {
    let interval = IdleCaptureInterval.interval(
      baseInterval: 10,
      idleThrottledInterval: IdleCaptureDefaults.throttledIntervalSeconds,
      idleSeconds: Int(IdleCaptureDefaults.idleThresholdSeconds) - 1,
      idleThresholdSeconds: IdleCaptureDefaults.idleThresholdSeconds
    )
    XCTAssertEqual(interval, 10)
  }

  func testAtThresholdSwitchesToThrottledInterval() {
    let interval = IdleCaptureInterval.interval(
      baseInterval: 10,
      idleThrottledInterval: IdleCaptureDefaults.throttledIntervalSeconds,
      idleSeconds: Int(IdleCaptureDefaults.idleThresholdSeconds),
      idleThresholdSeconds: IdleCaptureDefaults.idleThresholdSeconds
    )
    XCTAssertEqual(interval, IdleCaptureDefaults.throttledIntervalSeconds)
  }

  func testLongIdleStaysAtThrottledInterval() {
    let interval = IdleCaptureInterval.interval(
      baseInterval: 10,
      idleThrottledInterval: IdleCaptureDefaults.throttledIntervalSeconds,
      idleSeconds: 3600,
      idleThresholdSeconds: IdleCaptureDefaults.idleThresholdSeconds
    )
    XCTAssertEqual(interval, IdleCaptureDefaults.throttledIntervalSeconds)
  }

  func testNilIdleSecondsGetsBaseInterval() {
    // No idle reading available (e.g. CGEventSource unavailable) — never throttle
    // on missing data, since that could silently starve real activity capture.
    let interval = IdleCaptureInterval.interval(
      baseInterval: 10,
      idleThrottledInterval: 30,
      idleSeconds: nil,
      idleThresholdSeconds: 120
    )
    XCTAssertEqual(interval, 10)
  }

  // MARK: - IdleBatchClassifier coverage-gap regression

  /// Runs the real classifier. idleSecondsAtCapture is seconds since the last INPUT, not
  /// since the last screenshot: a brief activity blip mid-idle-stretch resets that clock,
  /// so the screenshot right after a blip only covers a short window backward. The
  /// throttled interval must be small enough that this never leaves more than
  /// maxAllowedUncoveredGapSeconds uncovered, or the whole batch silently falls out of
  /// idle classification.
  private func assess(_ samples: [(capturedAt: Int, idleSeconds: Int)]) -> IdleBatchAssessment? {
    IdleBatchClassifier.assess(
      samples.enumerated().map { index, sample in
        Screenshot(
          id: Int64(index), capturedAt: sample.capturedAt, filePath: "sim.hevc", fileSize: 1,
          idleSecondsAtCapture: sample.idleSeconds, isDeleted: false)
      })
  }

  func testWorstCaseBlipDuringIdleStaysWithinClassifierGapLimit() throws {
    // Simulate a full idle batch at the throttled cadence, with one brief
    // input blip landing 1 second before a capture tick — the worst-case
    // placement, since it minimizes the post-blip screenshot's backward
    // coverage while maximizing the uncovered predecessor gap.
    let interval = Int(IdleCaptureDefaults.throttledIntervalSeconds)
    var samples: [(capturedAt: Int, idleSeconds: Int)] = []
    var lastInputAt = -10_000  // fully idle long before the batch starts
    let blipTick = interval * 6
    var t = interval
    while t <= 900 {
      if t == blipTick {
        lastInputAt = t - 1  // blip 1s before this tick
      }
      samples.append((capturedAt: t, idleSeconds: t - lastInputAt))
      t += interval
    }

    let assessment = try XCTUnwrap(
      assess(samples), "the batch silently fell out of idle classification")
    // The blip leaves the time from the previous capture to the input uncovered.
    XCTAssertEqual(assessment.largestUncoveredGapSeconds, interval - 1)
  }

  func testFullyIdleBatchAtThrottledCadenceHasZeroGap() throws {
    // Sanity check: with no activity blip, consecutive throttled-cadence
    // screenshots fully cover the batch (each one's idle window reaches
    // back past the previous screenshot).
    let interval = Int(IdleCaptureDefaults.throttledIntervalSeconds)
    var samples: [(capturedAt: Int, idleSeconds: Int)] = []
    var t = interval
    while t <= 900 {
      samples.append((capturedAt: t, idleSeconds: t + 600))  // idle since well before batch start
      t += interval
    }

    XCTAssertEqual(try XCTUnwrap(assess(samples)).largestUncoveredGapSeconds, 0)
  }

  func testDisabledPreferenceAlwaysReturnsBaseInterval() {
    XCTAssertEqual(
      IdleCaptureInterval.effectiveInterval(baseInterval: 10, idleSeconds: 600, throttleEnabled: false),
      10
    )
  }

  // MARK: - IdleBatchClassifier integration

  private func screenshotsForSimulatedIdleBatch(
    batchStart: Int,
    batchEnd: Int,
    blipAt: Int? = nil
  ) -> [Screenshot] {
    var shots: [Screenshot] = []
    var lastInputAt = batchStart - 10_000
    var t = batchStart
    var id: Int64 = 1
    while t <= batchEnd {
      if blipAt == t {
        lastInputAt = t - 1
      }
      let idleSeconds = t - lastInputAt
      shots.append(
        Screenshot(
          id: id,
          capturedAt: t,
          filePath: "sim.hevc",
          fileSize: 1,
          idleSecondsAtCapture: idleSeconds,
          isDeleted: false
        )
      )
      id += 1
      let step = Int(
        IdleCaptureInterval.interval(
          baseInterval: 10,
          idleThrottledInterval: IdleCaptureDefaults.throttledIntervalSeconds,
          idleSeconds: idleSeconds,
          idleThresholdSeconds: IdleCaptureDefaults.idleThresholdSeconds
        ))
      t += max(1, step)
    }
    return shots
  }

  func testSimulatedThrottledIdleBatchPassesIdleBatchClassifier() {
    let batchStart = 0
    let batchEnd = 15 * 60
    let shots = screenshotsForSimulatedIdleBatch(batchStart: batchStart, batchEnd: batchEnd)
    XCTAssertNotNil(IdleBatchClassifier.assess(shots))
  }

  func testOneBlipAnywhereStillClassifiesAsIdle() throws {
    let interval = Int(IdleCaptureDefaults.throttledIntervalSeconds)
    for blip in stride(from: 0, through: 900, by: interval) {
      let shots = screenshotsForSimulatedIdleBatch(batchStart: 0, batchEnd: 900, blipAt: blip)
      let assessment = try XCTUnwrap(IdleBatchClassifier.assess(shots), "blip at \(blip)")
      XCTAssertLessThanOrEqual(
        assessment.largestUncoveredGapSeconds, IdleBatchRules.maxAllowedUncoveredGapSeconds,
        "blip at \(blip)")
    }
  }

  func testSimulatedThrottledIdleBatchWithBlipStillClassifiesAsIdle() {
    let batchStart = 0
    let batchEnd = 15 * 60
    let blip = Int(IdleCaptureDefaults.throttledIntervalSeconds) * 6
    let shots = screenshotsForSimulatedIdleBatch(batchStart: batchStart, batchEnd: batchEnd, blipAt: blip)
    XCTAssertNotNil(
      IdleBatchClassifier.assess(shots),
      "post-blip batch should still meet qualified-idle and coverage thresholds"
    )
  }
}
