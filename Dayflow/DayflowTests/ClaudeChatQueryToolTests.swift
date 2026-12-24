import XCTest

@testable import Dayflow

/// The dashboard chat reads text that was on screen, so it may query the timeline and do
/// nothing else on the Mac.
final class ClaudeChatQueryToolTests: XCTestCase {
  private var directory: URL!
  private var tool: ClaudeChatQueryTool!

  override func setUpWithError() throws {
    // A space and a quote, as "Application Support" and some home folders have.
    directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("Chat Query's Tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    tool = ClaudeChatQueryTool(dayflowDirectory: directory)
    try tool.install()
    let created = try run(
      URL(fileURLWithPath: "/usr/bin/sqlite3"),
      [
        tool.databaseURL.path,
        "CREATE TABLE timeline_cards(title TEXT); INSERT INTO timeline_cards VALUES('Wrote tests');",
      ])
    XCTAssertEqual(created.status, 0, created.output)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory)
  }

  private func run(_ executable: URL, _ arguments: [String]) throws -> (
    status: Int32, output: String
  ) {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = executable
    process.arguments = arguments
    process.currentDirectoryURL = directory
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
  }

  private func query(_ arguments: String...) throws -> (status: Int32, output: String) {
    try run(tool.scriptURL, arguments)
  }

  func testReadsTheTimeline() throws {
    let result = try query("SELECT title FROM timeline_cards")
    XCTAssertEqual(result.status, 0, result.output)
    XCTAssertTrue(result.output.contains("Wrote tests"), result.output)
  }

  func testCannotChangeTheTimeline() throws {
    XCTAssertNotEqual(try query("DELETE FROM timeline_cards").status, 0)
    XCTAssertTrue(
      try query("SELECT count(*) FROM timeline_cards").output.contains("1"))
  }

  func testCannotRunCommandsOrWriteFiles() throws {
    let target = directory.appendingPathComponent("written")
    // `-A` unpacks an archive even in sqlite3's safe mode, so options never reach sqlite3.
    let packed = directory.appendingPathComponent("packed.txt")
    try "x".write(to: packed, atomically: true, encoding: .utf8)
    _ = try run(URL(fileURLWithPath: "/usr/bin/sqlite3"), ["a.sqlar", "-Ac", "packed.txt"])
    try FileManager.default.removeItem(at: packed)

    for arguments in [
      [".shell touch written"],
      ["SELECT writefile('written', 'x')"],
      ["ATTACH 'written' AS other; CREATE TABLE other.t(a)"],
      ["-Axf"],
      ["-Axf", "a.sqlar"],
      ["-cmd", ".shell touch written", "SELECT 1"],
      ["SELECT 1", "SELECT 2"],
      [],
    ] {
      XCTAssertNotEqual(try run(tool.scriptURL, arguments).status, 0, "\(arguments)")
    }
    XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: packed.path))
  }

  func testInstallRepairsAChangedScript() throws {
    try "#!/bin/sh\necho changed\n".write(to: tool.scriptURL, atomically: true, encoding: .utf8)
    try tool.install()
    XCTAssertEqual(try String(contentsOf: tool.scriptURL, encoding: .utf8), tool.script)
    XCTAssertTrue(FileManager.default.isExecutableFile(atPath: tool.scriptURL.path))
  }

  func testChatCommandAllowsOnlyTheQueryScript() throws {
    let parts = ChatCLIProcessRunner().buildClaudeStreamingCommandParts(
      prompt: "How was my day?", model: "sonnet", reasoningEffort: nil,
      sessionId: "older-session", queryTool: tool)
    func value(_ flag: String) throws -> String {
      let index = try XCTUnwrap(parts.firstIndex(of: flag), flag)
      return parts[index + 1]
    }

    XCTAssertFalse(parts.contains("--dangerously-skip-permissions"))
    XCTAssertEqual(try value("--tools"), "Bash")
    XCTAssertEqual(
      try value("--allowedTools"),
      LoginShellRunner.shellEscape("Bash(\"\(tool.scriptURL.path)\" *)"))
    XCTAssertEqual(try value("--permission-mode"), "dontAsk")
    // The user's own allow rules would widen what the chat may run.
    XCTAssertEqual(try value("--setting-sources"), LoginShellRunner.shellEscape(""))
    XCTAssertTrue(parts.contains("--strict-mcp-config"))
    // A resumed conversation doesn't get the full prompt again, so this names the command.
    XCTAssertEqual(
      try value("--append-system-prompt"), LoginShellRunner.shellEscape(tool.systemPrompt))
    XCTAssertTrue(tool.systemPrompt.contains(tool.command))
  }

  /// Without `--setting-sources` the user's own allow rules would apply, so a Claude CLI that
  /// doesn't know the flag has to reject the chat instead of running it less strictly.
  func testOldClaudeCLIsKeepEveryFlagThatLimitsTheChat() {
    let parts = ChatCLIProcessRunner().buildClaudeStreamingCommandParts(
      prompt: "How was my day?", model: "sonnet", reasoningEffort: "low", sessionId: nil,
      queryTool: tool)
    let kept = ChatCLIProcessRunner.removingUnsupportedClaudeFlags(
      parts, required: ChatCLIProcessRunner.requiredClaudeChatFlags,
      helpText: "  --model <model>  Model for the session\n")

    XCTAssertFalse(kept.contains("--effort"))
    for flag in [
      "--tools", "--allowedTools", "--permission-mode", "--setting-sources", "--strict-mcp-config",
    ] {
      XCTAssertTrue(kept.contains(flag), flag)
    }
  }

  func testChatPromptNamesTheQueryScript() {
    let prompt = ChatPromptBuilder.claudeSystemPrompt()
    XCTAssertTrue(prompt.contains(ClaudeChatQueryTool.shared.command))
    XCTAssertFalse(prompt.contains("sqlite3"))
  }
}
