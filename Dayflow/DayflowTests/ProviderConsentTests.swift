//
//  ProviderConsentTests.swift
//  DayflowTests
//

import XCTest

@testable import Dayflow

final class ProviderConsentTests: XCTestCase {
  private var suiteName: String!
  private var defaults: UserDefaults!
  private var store: ProviderConsentStore!

  override func setUp() {
    super.setUp()
    suiteName = "ProviderConsentTests.\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)!
    store = ProviderConsentStore(defaults: defaults)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
    super.tearDown()
  }

  func testLocalAndLANHostsNeedNoConsent() {
    XCTAssertNil(ProviderConsentDescriptors.forHTTPURL(URL(string: "http://localhost:11434/v1")))
    XCTAssertNil(ProviderConsentDescriptors.forHTTPURL(URL(string: "http://127.0.0.1:11434/v1")))
    XCTAssertNil(ProviderConsentDescriptors.forHTTPURL(URL(string: "http://192.168.1.20:8080/v1")))
    XCTAssertNil(ProviderConsentDescriptors.forHTTPURL(URL(string: "https://mac-studio.local/v1")))
  }

  func testGeminiHostMapsToNamedDescriptor() {
    let descriptor = ProviderConsentDescriptors.forHTTPURL(
      URL(string: "https://generativelanguage.googleapis.com/v1beta/models"))
    XCTAssertEqual(descriptor?.key, "http.generativelanguage.googleapis.com")
    XCTAssertEqual(descriptor?.destination, "generativelanguage.googleapis.com")
    XCTAssertFalse(descriptor?.providerName.isEmpty ?? true)
    // Timeline prompts include the user's full name; the disclosure must say so.
    XCTAssertTrue(descriptor?.dataSummary.contains("name") ?? false)
  }

  /// The prompt must name the provider for the addresses the presets really use.
  func testPresetHostsMapToNamedDescriptors() throws {
    let presets: [(OpenAICompatibleConfiguration, name: String, key: String)] = [
      (.openRouter(modelID: "m"), "OpenRouter", "http.openrouter.ai"),
      (.requesty(modelID: "m"), "Requesty", "http.router.requesty.ai"),
      (.siliconFlow(modelID: "m"), "SiliconFlow", "http.api.siliconflow.com"),
    ]
    for preset in presets {
      let url = try XCTUnwrap(preset.0.chatCompletionsURL)
      let descriptor = ProviderConsentDescriptors.forHTTPURL(url)
      XCTAssertEqual(descriptor?.providerName, preset.name)
      XCTAssertEqual(descriptor?.key, preset.key)
    }
  }

  func testUnknownInternetHostFallsBackToHostScopedKey() {
    let descriptor = ProviderConsentDescriptors.forHTTPURL(
      URL(string: "https://llm.example.com/v1/chat/completions"))
    XCTAssertEqual(descriptor?.key, "http.llm.example.com")
    XCTAssertEqual(descriptor?.destination, "llm.example.com")
  }

  func testNonDefaultPortIsPartOfTheKey() {
    let descriptor = ProviderConsentDescriptors.forHTTPURL(
      URL(string: "https://llm.example.com:8443/v1/chat/completions"))
    XCTAssertEqual(descriptor?.key, "http.llm.example.com:8443")
    XCTAssertEqual(descriptor?.destination, "llm.example.com:8443")
  }

  func testDefaultPortIsDroppedFromTheKey() {
    let descriptor = ProviderConsentDescriptors.forHTTPURL(
      URL(string: "https://llm.example.com:443/v1/chat/completions"))
    XCTAssertEqual(descriptor?.key, "http.llm.example.com")
    let httpDescriptor = ProviderConsentDescriptors.forHTTPURL(
      URL(string: "http://llm.example.com:8080/v1/chat/completions"))
    XCTAssertEqual(httpDescriptor?.key, "http.llm.example.com:8080")
  }

  /// One prompt per provider covers every send path: the disclosure names all
  /// data shapes (screenshots, extracted text, prompts, Daily Brief task text)
  /// and every destination, including the web fallback the docket handoff uses
  /// when the provider's desktop app is not installed.
  func testCLIDescriptorsCoverEverySendPath() {
    let claude = ProviderConsentDescriptors.forCLITool(.claude)
    XCTAssertTrue(claude.destination.contains("api.anthropic.com"))
    XCTAssertTrue(claude.destination.contains("claude.ai"))
    XCTAssertTrue(claude.dataSummary.contains("screenshots"))
    XCTAssertTrue(claude.dataSummary.contains("Daily Brief"))
    XCTAssertTrue(claude.dataSummary.contains("name"))
    let codex = ProviderConsentDescriptors.forCLITool(.codex)
    XCTAssertTrue(codex.destination.contains("api.openai.com"))
    XCTAssertTrue(codex.destination.contains("chatgpt.com"))
    XCTAssertTrue(codex.dataSummary.contains("screenshots"))
    XCTAssertTrue(codex.dataSummary.contains("Daily Brief"))
  }

  func testCLIDescriptorsAreToolScoped() {
    XCTAssertEqual(ProviderConsentDescriptors.forCLITool(.claude).key, "cli.claude")
    XCTAssertEqual(ProviderConsentDescriptors.forCLITool(.codex).key, "cli.codex")
    XCTAssertEqual(ProviderConsentDescriptors.forCLITool(.agy).key, "cli.agy")
  }

  func testConsentIsRememberedPerKey() {
    XCTAssertFalse(store.hasConsented(key: "cli.claude"))
    store.recordConsent(key: "cli.claude")
    XCTAssertTrue(store.hasConsented(key: "cli.claude"))
    XCTAssertFalse(store.hasConsented(key: "cli.codex"))
  }

  func testConsentRecordedInOneSuiteIsNotVisibleInAnother() {
    store.recordConsent(key: "cli.claude")
    let otherDefaults = UserDefaults(suiteName: "ProviderConsentTests.other.\(UUID().uuidString)")!
    XCTAssertFalse(ProviderConsentStore(defaults: otherDefaults).hasConsented(key: "cli.claude"))
  }

  // MARK: - Coordinator queueing

  private static let claudeDescriptor = ProviderConsentDescriptor(
    key: "cli.claude", providerName: "Claude", destination: "api.anthropic.com",
    dataSummary: "data")
  private static let codexDescriptor = ProviderConsentDescriptor(
    key: "cli.codex", providerName: "Codex", destination: "api.openai.com",
    dataSummary: "data")

  /// Set on the main actor right before a request, which registers itself without
  /// giving the main actor up. So once this reads true, the request is waiting.
  @MainActor private final class Started {
    var value = false
  }

  @MainActor private func makeCoordinator() -> ProviderConsentCoordinator {
    let coordinator = ProviderConsentCoordinator()
    coordinator.presentHost = {}
    return coordinator
  }

  @MainActor private func request(
    _ descriptor: ProviderConsentDescriptor, from coordinator: ProviderConsentCoordinator
  ) async -> Task<Bool, Never> {
    let started = Started()
    let task = Task { @MainActor in
      started.value = true
      return await coordinator.requestConsent(for: descriptor)
    }
    await waitUntil("the request to register") { started.value }
    return task
  }

  @MainActor private func waitUntil(_ what: String, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(10)
    while !condition(), Date() < deadline {
      try? await Task.sleep(nanoseconds: 5_000_000)
    }
    XCTAssertTrue(condition(), "Timed out waiting for \(what)")
  }

  /// Approving one provider must never resume or authorize a concurrent send
  /// to another provider: each decision resumes only its own waiters.
  @MainActor
  func testApprovalResumesOnlyTheShownProvider() async {
    let coordinator = makeCoordinator()
    let claudeTask = await request(Self.claudeDescriptor, from: coordinator)
    let codexTask = await request(Self.codexDescriptor, from: coordinator)
    await waitUntil("Claude's prompt") { coordinator.pendingDescriptor?.key == "cli.claude" }

    coordinator.respond(true)
    let claudeAllowed = await claudeTask.value
    XCTAssertTrue(claudeAllowed)

    // Codex was not resumed by Claude's approval: it is still waiting on its
    // own modal, which the coordinator presents after the dismissal settles.
    await waitUntil("Codex's prompt") { coordinator.pendingDescriptor?.key == "cli.codex" }

    coordinator.respond(false)
    let codexAllowed = await codexTask.value
    XCTAssertFalse(codexAllowed)
    XCTAssertFalse(coordinator.isShowingModal)
  }

  /// Two waits on the same provider share its single prompt.
  @MainActor
  func testConcurrentWaitsForSameProviderShareOnePrompt() async {
    let coordinator = makeCoordinator()
    var prompts = 0
    coordinator.presentHost = { prompts += 1 }
    let first = await request(Self.claudeDescriptor, from: coordinator)
    let second = await request(Self.claudeDescriptor, from: coordinator)
    await waitUntil("Claude's prompt") { coordinator.pendingDescriptor?.key == "cli.claude" }

    coordinator.respond(true)
    let firstAllowed = await first.value
    let secondAllowed = await second.value
    XCTAssertTrue(firstAllowed)
    XCTAssertTrue(secondAllowed)

    // `respond` schedules the next prompt on the main queue. Let that turn pass:
    // no second modal may come up for the same provider.
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async { continuation.resume() }
    }
    XCTAssertEqual(prompts, 1)
    XCTAssertNil(coordinator.pendingDescriptor)
    XCTAssertFalse(coordinator.isShowingModal)
  }
}
