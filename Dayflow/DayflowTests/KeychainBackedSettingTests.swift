import XCTest

@testable import Dayflow

/// Secrets that used to be plain text in the app's settings move to the Keychain.
final class KeychainBackedSettingTests: XCTestCase {
  private final class FakeKeychain: OpenAICompatibleKeychainStoring {
    var items: [String: String] = [:]
    var isLocked = false

    func retrieve(for provider: String) -> String? { isLocked ? nil : items[provider] }

    func store(_ apiKey: String, for provider: String) -> Bool {
      guard !isLocked else { return false }
      items[provider] = apiKey
      return true
    }

    func delete(for provider: String) -> Bool {
      guard !isLocked else { return false }
      items[provider] = nil
      return true
    }
  }

  private let keychain = FakeKeychain()
  private let suiteName = "KeychainBackedSettingTests"
  private lazy var defaults = UserDefaults(suiteName: suiteName)!
  private lazy var setting = KeychainBackedSetting(
    legacyDefaultsKey: "oldKey", keychainProvider: "item", keychain: keychain, defaults: defaults)

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
    super.tearDown()
  }

  func testFirstReadMovesThePlainTextCopy() {
    defaults.set(" secret\n", forKey: "oldKey")

    XCTAssertEqual(setting.load(), "secret")
    XCTAssertEqual(keychain.items["item"], "secret")
    XCTAssertNil(defaults.string(forKey: "oldKey"))
    XCTAssertEqual(setting.load(), "secret")
  }

  func testLockedKeychainKeepsTheSecretUntilItCanBeMoved() {
    defaults.set("secret", forKey: "oldKey")
    keychain.isLocked = true
    XCTAssertEqual(setting.load(), "secret")
    XCTAssertEqual(defaults.string(forKey: "oldKey"), "secret")

    keychain.isLocked = false
    XCTAssertEqual(setting.load(), "secret")
    XCTAssertNil(defaults.string(forKey: "oldKey"))
  }

  func testSaveNeverWritesPlainText() {
    XCTAssertTrue(setting.save(" new "))
    XCTAssertEqual(keychain.items["item"], "new")
    XCTAssertNil(defaults.string(forKey: "oldKey"))

    keychain.isLocked = true
    XCTAssertFalse(setting.save("newer"))
    XCTAssertNil(defaults.string(forKey: "oldKey"))
  }

  func testSavingAnEmptyValueDeletesBothCopies() {
    keychain.items["item"] = "secret"
    defaults.set("older", forKey: "oldKey")

    XCTAssertTrue(setting.save("  "))
    XCTAssertNil(setting.load())
    XCTAssertNil(defaults.string(forKey: "oldKey"))
  }
}
