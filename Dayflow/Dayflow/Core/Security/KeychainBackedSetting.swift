import Foundation

/// A secret that older versions kept as plain text in the app's settings. It now lives in the
/// Keychain; the first read moves an old value over and deletes the plain-text copy.
struct KeychainBackedSetting {
  static let localAPIKey = KeychainBackedSetting(
    legacyDefaultsKey: "llmLocalAPIKey", keychainProvider: "local")
  static let studioQueueToken = KeychainBackedSetting(
    legacyDefaultsKey: "studioBatchQueueToken", keychainProvider: "studio-queue")

  let legacyDefaultsKey: String
  let keychainProvider: String
  var keychain: OpenAICompatibleKeychainStoring = KeychainManager.shared
  var defaults: UserDefaults = .standard

  /// The saved secret without surrounding whitespace, or nil when there is none.
  func load() -> String? {
    if let legacy = trimmed(defaults.string(forKey: legacyDefaultsKey)) {
      // If the Keychain is locked, keep the old copy so the secret isn't lost; the next read
      // tries again.
      if keychain.store(legacy, for: keychainProvider) {
        defaults.removeObject(forKey: legacyDefaultsKey)
      }
      return legacy
    }
    return trimmed(keychain.retrieve(for: keychainProvider))
  }

  /// Saves the secret, or deletes it when `value` is empty. Returns false, with the earlier
  /// secret still in place, if the Keychain refused.
  @discardableResult
  func save(_ value: String) -> Bool {
    let saved: Bool
    if let value = trimmed(value) {
      saved = keychain.store(value, for: keychainProvider)
    } else {
      saved = keychain.delete(for: keychainProvider)
    }
    if saved { defaults.removeObject(forKey: legacyDefaultsKey) }
    return saved
  }

  private func trimmed(_ value: String?) -> String? {
    let result = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return result.isEmpty ? nil : result
  }
}
