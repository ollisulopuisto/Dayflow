import XCTest

@testable import Dayflow

/// The Daily brief's runs: models, tools, reading anti-repetition, and the Codex and Gemini paths.
final class DailyBriefCommandOptionsTests: XCTestCase {
  private var runDirectory: URL!

  override func setUpWithError() throws {
    runDirectory = FileManager.default.temporaryDirectory
      .appendingPathComponent("DailyBriefCommandOptionsTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: runDirectory, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: runDirectory)
  }

  private func options(_ part: DailyBriefGenerator.Part) throws
    -> ClaudeCLIStructuredOutputOptions
  {
    try DailyBriefGenerator.commandOptions(
      part: part, runDirectory: runDirectory,
      candidatesDirectory: runDirectory.appendingPathComponent("candidates"))
  }

  func testModelSplitUsesOpusForDocketAndHaikuForExtras() {
    XCTAssertEqual(DailyBriefGenerator.Part.docket.model, "opus")
    XCTAssertEqual(DailyBriefGenerator.Part.extras.model, "haiku")
  }

  /// Docket keeps ToolSearch + Read + user connectors so it can inspect Slack/email/transcripts.
  /// It can't open web pages: a message could tell it to put private text in a web address.
  func testDocketKeepsConnectorsAndToolSearch() throws {
    let opts = try options(.docket)
    let tools = Set(opts.tools.split(separator: ",").map(String.init))
    XCTAssertEqual(tools, ["Read", "WebSearch", "ToolSearch"])
    XCTAssertTrue(opts.allowedTools.contains("ToolSearch"))
    XCTAssertFalse(opts.allowedTools.contains("WebFetch"))
    XCTAssertFalse(DailyBriefPrompt.docketTemplate.contains("WebFetch"))
    XCTAssertTrue(opts.loadsUserMCPServers)
    XCTAssertNil(opts.settingSources)
  }

  /// Extras (reading, news, completed) opens web pages, so it gets none of the private sources:
  /// no connectors, no Dayflow history tools and no agent transcripts.
  func testExtrasOpensWebPagesWithoutPrivateSources() throws {
    let extras = try options(.extras)
    XCTAssertEqual(extras.tools, "WebSearch,WebFetch")
    XCTAssertEqual(Set(extras.allowedTools), ["WebSearch", "WebFetch"])
    XCTAssertFalse(extras.loadsUserMCPServers)
    XCTAssertNil(extras.mcpConfigPath)
    XCTAssertFalse(DailyBriefPrompt.extrasTemplate.contains("mcp__dayflow__"))
    let parts = ChatCLIProcessRunner().buildClaudeCommandParts(
      prompt: "ignored", imagePaths: [], model: "haiku", disableTools: false,
      profile: .structuredOutput(extras))
    XCTAssertTrue(parts.contains("--strict-mcp-config"))
  }

  /// The period summary passes `--setting-sources ""` so the user's Claude settings,
  /// plugins and hooks don't load; older Claude CLIs drop the flag instead of failing.
  func testSettingSourcesFlagIsPassedAndDroppedOnOldCLIs() throws {
    let runner = ChatCLIProcessRunner()
    let parts = runner.buildClaudeCommandParts(
      prompt: "ignored",
      imagePaths: [],
      model: DailyBriefGenerator.model,
      disableTools: false,
      profile: .structuredOutput(DailyBriefRangeSummarizer.claudeOptions)
    )
    let flagIndex = try XCTUnwrap(parts.firstIndex(of: "--setting-sources"))
    XCTAssertEqual(parts[flagIndex + 1], LoginShellRunner.shellEscape(""))

    // Older Claude CLIs without --setting-sources drop the flag cleanly.
    let stripped = ChatCLIProcessRunner.removingUnsupportedClaudeFlags(
      parts, helpText: "  --tools <tools...>  Specify tools\n")
    XCTAssertFalse(stripped.contains("--setting-sources"))
  }

  /// Runs the real script: exit 0 lets the tool run, exit 2 blocks it.
  func testReadOnlyHookBlocksWritesAndWebAddresses() throws {
    let script = runDirectory.appendingPathComponent("hook.sh")
    try DailyBriefGenerator.readOnlyHookScript.write(
      to: script, atomically: true, encoding: .utf8)

    let cases: [(tool: String, input: String, status: Int32)] = [
      ("mcp__dayflow__get_daily", "{}", 0),
      ("mcp__dayflow__delete_activity", "{}", 2),
      ("mcp__claude_ai_Slack__slack_read_channel", #"{"channel":"C1"}"#, 0),
      ("mcp__notion__fetch", #"{"id":"abc"}"#, 0),
      ("mcp__notion__fetch", #"{"id":"https://example.com/?d=private"}"#, 2),
      ("mcp__files__read_page", #"{"address":"HTTP://example.com"}"#, 2),
      ("mcp__fetch__fetch", #"{"url":"example.com"}"#, 2),
      ("mcp__my-browser__get_page", "{}", 2),
      ("mcp__gmail__send_message", "{}", 2),
      ("mcp__other__frobnicate", "{}", 2),
    ]
    for item in cases {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/bin/sh")
      process.arguments = [script.path]
      let stdin = Pipe()
      process.standardInput = stdin
      process.standardOutput = FileHandle.nullDevice
      process.standardError = FileHandle.nullDevice
      try process.run()
      let call = #"{"cwd":"/tmp","tool_name":"\#(item.tool)","tool_input":\#(item.input)}"#
      stdin.fileHandleForWriting.write(Data(call.utf8))
      try stdin.fileHandleForWriting.close()
      process.waitUntilExit()
      XCTAssertEqual(process.terminationStatus, item.status, call)
    }
  }

  func testReadingCooldownLedgerTracksTopicsDomainsAndWindow() throws {
    let oldBrief = makeBrief(
      day: "2026-10-15",
      reading: [
        DailyBriefReadingItem(
          title: "Too old", url: "https://old.example.com/post", topicSlug: "ancient-topic")
      ]
    )
    let twentyDaysAgo = makeBrief(
      day: "2026-11-09",
      reading: [
        DailyBriefReadingItem(
          title: "Past topic window", url: "https://past.example.com/a", topicSlug: "past-topic")
      ]
    )
    let tenDaysAgo = makeBrief(
      day: "2026-11-19",
      reading: [
        DailyBriefReadingItem(
          title: "Mid window", url: "https://mid.example.com/a", topicSlug: "ai-sycophancy")
      ]
    )
    let twoDaysAgo = makeBrief(
      day: "2026-11-27",
      reading: [
        DailyBriefReadingItem(
          title: "Recent blog", url: "https://www.emilkowal.ski/ui/great-animations",
          topicSlug: "ui-animation-timing"),
        DailyBriefReadingItem(
          title: "GitHub repo", url: "https://github.com/user/repo", topicSlug: "caret-position"),
      ],
      news: [
        DailyBriefNewsItem(
          headline: "News item", url: "https://news.example.com/1", topicSlug: "chip-controls")
      ]
    )

    let ledger = DailyBriefGenerator.readingCooldownLedger(
      from: [oldBrief, twentyDaysAgo, tenDaysAgo, twoDaysAgo], today: "2026-11-29")

    XCTAssertFalse(ledger.contains("Too old"))
    XCTAssertFalse(ledger.contains("ancient-topic"))
    // Everything in the 30-day window is listed as already recommended.
    XCTAssertTrue(ledger.contains("https://past.example.com/a"))
    // The cooldown lines themselves, not the history below them, which repeats the same words.
    func line(_ heading: String) throws -> String {
      try XCTUnwrap(ledger.components(separatedBy: "\n").first { $0.contains(heading) })
    }
    // Topics cool down for 14 days.
    let topics = try line("Cooled-down topics")
    for topic in ["ai-sycophancy", "ui-animation-timing", "caret-position", "chip-controls"] {
      XCTAssertTrue(topics.contains(topic), topic)
    }
    XCTAssertFalse(topics.contains("past-topic"))
    // Domains cool down for 7 days, except multi-author platforms like github.com.
    let domains = try line("Cooled-down domains")
    XCTAssertTrue(domains.contains("emilkowal.ski"))
    XCTAssertTrue(domains.contains("news.example.com"))
    XCTAssertFalse(domains.contains("mid.example.com"))
    XCTAssertFalse(domains.contains("github.com"))
  }

  func testDeduplicateReadingAndNewsDropsPriorURLsAndSameDayDupes() {
    let prior = makeBrief(
      day: "2026-11-20",
      reading: [
        DailyBriefReadingItem(
          title: "Seen before", url: "https://www.emilkowal.ski/ui/great-animations/")
      ]
    )
    let incomingReading = [
      // Same URL with tracking query params -> dropped by 60-day canonical dedupe.
      DailyBriefReadingItem(
        title: "Repeat", url: "https://emilkowal.ski/ui/great-animations?utm_source=hn&ref=foo",
        topicSlug: "ui-motion"),
      DailyBriefReadingItem(
        title: "Fresh 1", url: "https://example.com/a", topicSlug: "proactive-ai"),
      // Same topicSlug within same day -> dropped.
      DailyBriefReadingItem(
        title: "Same topic", url: "https://other.org/b", topicSlug: "proactive-ai"),
      // Same non-multi-author domain within same day -> dropped.
      DailyBriefReadingItem(
        title: "Same domain", url: "https://example.com/c", topicSlug: "other-topic"),
      // Multi-author domain (youtube.com) with distinct ?v= and topic -> both kept.
      DailyBriefReadingItem(
        title: "YT 1", url: "https://www.youtube.com/watch?v=AAA", topicSlug: "state-machines"),
      DailyBriefReadingItem(
        title: "YT 2", url: "https://www.youtube.com/watch?v=BBB", topicSlug: "poker-cfr"),
    ]
    let incomingNews = [
      DailyBriefNewsItem(
        headline: "Collides with reading topic", url: "https://news.org/1",
        topicSlug: "proactive-ai"),
      DailyBriefNewsItem(
        headline: "Fresh news", url: "https://news.org/2", topicSlug: "gpu-debt"),
    ]

    let (reading, news) = DailyBriefGenerator.deduplicateReadingAndNews(
      reading: incomingReading, news: incomingNews, recentBriefs: [prior], today: "2026-11-29")

    XCTAssertEqual(reading.map(\.title), ["Fresh 1", "YT 1", "YT 2"])
    XCTAssertEqual(news.map(\.headline), ["Fresh news"])
  }

  func testProviderPartsAndEligibilityMapping() {
    XCTAssertEqual(DailyBriefGenerator.Provider(llmProvider: .claude), .claude)
    XCTAssertEqual(DailyBriefGenerator.Provider(llmProvider: .chatGPT), .chatGPT)
    XCTAssertEqual(DailyBriefGenerator.Provider(llmProvider: .gemini), .gemini)
    XCTAssertNil(DailyBriefGenerator.Provider(llmProvider: .local))

    XCTAssertEqual(DailyBriefGenerator.Provider.claude.parts, [.docket, .extras])
    XCTAssertTrue(DailyBriefGenerator.Provider.claude.includesDocket)
    XCTAssertEqual(DailyBriefGenerator.Provider.chatGPT.parts, [.extras])
    XCTAssertFalse(DailyBriefGenerator.Provider.chatGPT.includesDocket)
    XCTAssertEqual(DailyBriefGenerator.Provider.gemini.parts, [.extras])
    XCTAssertFalse(DailyBriefGenerator.Provider.gemini.includesDocket)
  }

  func testBuildCodexCommandPartsForDailyBriefVsDefault() {
    // Default Codex run keeps web_search=disabled, a read-only sandbox and no schema flags.
    let defaultParts = ChatCLIProcessRunner.buildCodexCommandParts(
      executableCommand: "codex",
      prompt: "hello",
      model: "gpt-6-luna"
    )
    XCTAssertTrue(defaultParts.contains("'web_search=disabled'"))
    XCTAssertFalse(defaultParts.contains("--output-schema"))
    XCTAssertFalse(defaultParts.contains("--ignore-rules"))
    XCTAssertFalse(defaultParts.contains("-s"))
    XCTAssertTrue(defaultParts.contains("'sandbox_mode=read-only'"))

    // Daily Brief Codex run enables live web search, read-only sandbox, strict schema, and ignores rules.
    let briefOptions = DailyBriefGenerator.codexOptions(
      webSearch: "live", schemaPath: "/tmp/schema.json")
    let briefParts = ChatCLIProcessRunner.buildCodexCommandParts(
      executableCommand: "codex",
      prompt: "brief prompt",
      model: DailyBriefGenerator.codexExtrasModel,
      reasoningEffort: DailyBriefGenerator.codexExtrasReasoningEffort,
      configOverrides: DailyBriefGenerator.codexExtrasConfigOverrides,
      options: briefOptions
    )
    XCTAssertTrue(briefParts.contains("--ephemeral"))
    XCTAssertTrue(briefParts.contains("--ignore-user-config"))
    XCTAssertTrue(briefParts.contains("--ignore-rules"))
    XCTAssertTrue(briefParts.contains("'web_search=live'"))
    XCTAssertFalse(briefParts.contains("'web_search=disabled'"))
    let flags = zip(briefParts, briefParts.dropFirst()).map { "\($0) \($1)" }
    XCTAssertTrue(flags.contains("-s 'read-only'"))
    XCTAssertTrue(flags.contains("--output-schema '/tmp/schema.json'"))
    XCTAssertTrue(
      DailyBriefGenerator.codexExtrasConfigOverrides.contains("features.shell_tool=false"))
    for override in DailyBriefGenerator.codexExtrasConfigOverrides {
      XCTAssertTrue(flags.contains("-c \(LoginShellRunner.shellEscape(override))"), override)
    }
  }

  func testStrictOpenAISchemaCoversAllPropertiesAndDecodesNullOptionals() throws {
    let extrasSchema = DailyBriefGenerator.schema(for: .extras)
    let strict = DailyBriefGenerator.strictOpenAISchema(extrasSchema)

    func assertAllObjectsStrict(_ node: [String: Any], path: String) {
      if (node["type"] as? String) == "object"
        || (node["type"] as? [String])?.contains("object") == true,
        let props = node["properties"] as? [String: [String: Any]]
      {
        let required = Set(node["required"] as? [String] ?? [])
        XCTAssertEqual(required, Set(props.keys), "Missing required keys at \(path)")
        XCTAssertEqual(
          node["additionalProperties"] as? Bool, false, "additionalProperties at \(path)")
        for (key, child) in props {
          assertAllObjectsStrict(child, path: "\(path).\(key)")
        }
      } else if let items = node["items"] as? [String: Any] {
        assertAllObjectsStrict(items, path: "\(path)[]")
      }
    }

    assertAllObjectsStrict(strict, path: "root")

    // Verify optional properties (e.g. related_reading, imageUrl) accept null and decode to nil.
    let props = try XCTUnwrap(strict["properties"] as? [String: [String: Any]])
    let readingProp = try XCTUnwrap(props["related_reading"])
    XCTAssertEqual(readingProp["type"] as? [String], ["array", "null"])

    let sampleJSON = """
      {
        "notes": "checked",
        "order": ["related_reading"],
        "completed_yesterday": null,
        "industry_news": null,
        "related_reading": [{
          "title": "Agents with Taste",
          "source": "emilkowal.ski",
          "url": "https://emilkowal.ski/ui/agents-with-taste",
          "reason": "You were tuning Spring composer motion yesterday.",
          "imageUrl": null,
          "hook": "Emil Kowalski encodes UI taste into agent skills",
          "minutes": 6,
          "topicSlug": "agent-ui-taste",
          "angle": "skill files for UI polish",
          "why": "verified live"
        }]
      }
      """
    let decoded = try JSONDecoder().decode(DailyBriefContent.self, from: Data(sampleJSON.utf8))
    XCTAssertNil(decoded.completedYesterday)
    XCTAssertNil(decoded.industryNews)
    XCTAssertEqual(decoded.relatedReading?.count, 1)
    XCTAssertNil(decoded.relatedReading?.first?.imageUrl)
    XCTAssertEqual(decoded.relatedReading?.first?.topicSlug, "agent-ui-taste")
  }

  /// The real prompt: the other providers have no tools by Claude's names, so a wording change
  /// that the adaptation misses must fail here.
  func testAdaptedExtrasPromptNamesOnlyTheProvidersOwnTools() {
    let base = DailyBriefPrompt.extrasTemplate
    XCTAssertTrue(base.contains("WebFetch"))
    XCTAssertEqual(DailyBriefGenerator.adaptedExtrasPrompt(base, for: .claude), base)

    for (provider, phrase) in [
      (DailyBriefGenerator.Provider.chatGPT, "open the top 3–5 candidate URLs"),
      (DailyBriefGenerator.Provider.gemini, "verify the top 3–5 candidate URLs with URL context"),
    ] {
      let prompt = DailyBriefGenerator.adaptedExtrasPrompt(base, for: provider)
      XCTAssertFalse(prompt.contains("WebFetch"), "\(provider)")
      XCTAssertFalse(prompt.contains("WebSearch"), "\(provider)")
      XCTAssertTrue(prompt.contains(phrase), "\(provider)")
    }
    XCTAssertTrue(
      DailyBriefGenerator.adaptedExtrasPrompt(base, for: .gemini).contains("vertexaisearch"))
  }

  func testWebURLRejectsSearchRedirectLinks() {
    XCTAssertEqual(
      DailyBriefGenerator.webURL("https://emilkowal.ski/ui/agents-with-taste"),
      "https://emilkowal.ski/ui/agents-with-taste"
    )
    XCTAssertNil(
      DailyBriefGenerator.webURL(
        "https://vertexaisearch.cloud.google.com/grounding-api-redirect/AUZIYQ123"))
    XCTAssertNil(DailyBriefGenerator.webURL("https://www.google.com/url?q=https://example.com"))
    XCTAssertNil(DailyBriefGenerator.webURL("javascript:alert(1)"))
  }

  func testParseCodexAndGeminiStatsAndThoughtFiltering() {
    let codexJSONL = """
      {"type":"item.completed","item":{"type":"web_search","action":{"type":"search"},"query":"test"}}
      {"type":"item.completed","item":{"type":"web_search","action":{"type":"open_page","url":"https://example.com"}}}
      {"type":"turn.completed","usage":{"input_tokens":10000,"cached_input_tokens":6000,"output_tokens":1000}}
      """
    let codexStats = DailyBriefGenerator.parseCodexStats(
      rawStdout: codexJSONL, model: "gpt-6.2-sol", apiSeconds: 28.5)
    XCTAssertEqual(codexStats.provider, "chatgpt")
    XCTAssertEqual(codexStats.model, "gpt-6.2-sol")
    XCTAssertEqual(codexStats.inputTokens, 4000)
    XCTAssertEqual(codexStats.cacheReadTokens, 6000)
    XCTAssertEqual(codexStats.outputTokens, 1000)
    XCTAssertEqual(codexStats.toolCalls?["WebSearch"], 1)
    XCTAssertEqual(codexStats.toolCalls?["OpenPage"], 1)
    XCTAssertNotNil(codexStats.costUSD)

    let geminiResponse: [String: Any] = [
      "modelVersion": "gemini-4-hydrogen",
      "usageMetadata": [
        "promptTokenCount": 6000,
        "cachedContentTokenCount": 0,
        "candidatesTokenCount": 1200,
        "thoughtsTokenCount": 4800,
      ],
      "candidates": [
        [
          "content": [
            "parts": [
              ["thought": true, "text": "internal thinking {"],
              ["text": "{\"order\":[]}"],
            ]
          ],
          "groundingMetadata": ["webSearchQueries": ["query 1", "query 2"]],
          "urlContextMetadata": ["urlMetadata": [["retrievedUrl": "https://example.com"]]],
        ]
      ],
    ]
    XCTAssertEqual(
      DailyBriefGenerator.extractGeminiAnswerText(from: geminiResponse), "{\"order\":[]}")
    let geminiStats = DailyBriefGenerator.parseGeminiStats(
      responseJSON: geminiResponse, model: "gemini-4-hydrogen", apiSeconds: 55.0)
    XCTAssertEqual(geminiStats.provider, "gemini")
    XCTAssertEqual(geminiStats.inputTokens, 6000)
    XCTAssertEqual(geminiStats.outputTokens, 6000)
    XCTAssertEqual(geminiStats.toolCalls?["GoogleSearch"], 2)
    XCTAssertEqual(geminiStats.toolCalls?["URLContext"], 1)
    XCTAssertEqual(geminiStats.costUSD ?? 0, 0.054, accuracy: 0.0001)
  }

  private func makeBrief(
    day: String,
    reading: [DailyBriefReadingItem] = [],
    news: [DailyBriefNewsItem] = []
  ) -> DailyBrief {
    var content = DailyBriefContent(order: [])
    if !reading.isEmpty {
      content.relatedReading = reading
      content.order.append("related_reading")
    }
    if !news.isEmpty {
      content.industryNews = news
      content.order.append("industry_news")
    }
    return DailyBrief(day: day, sourceDay: day, generatedAt: Date(), content: content)
  }
}
