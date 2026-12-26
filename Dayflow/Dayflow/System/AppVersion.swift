import Foundation
import Sparkle

/// The version text people see. This fork keeps upstream's version number between releases, so
/// only the build number tells two of its builds apart.
enum AppVersion {
  static var current: String {
    let info = Bundle.main.infoDictionary
    return text(
      version: info?["CFBundleShortVersionString"] as? String ?? "",
      build: info?["CFBundleVersion"] as? String ?? "")
  }

  static func text(version: String, build: String) -> String {
    if build.isEmpty { return version }
    return version.isEmpty ? build : "\(version) (\(build))"
  }
}

/// Makes Sparkle's windows show the build number too, "You're up to date!" included.
/// Swift imports the first method without the word "Display" that its Objective-C name has.
final class BuildVersionDisplay: NSObject, SUVersionDisplay {
  func formatUpdateVersion(
    fromUpdate update: SUAppcastItem,
    andBundleDisplayVersion inOutBundleDisplayVersion: AutoreleasingUnsafeMutablePointer<NSString>,
    withBundleVersion bundleVersion: String
  ) -> String {
    inOutBundleDisplayVersion.pointee =
      AppVersion.text(
        version: inOutBundleDisplayVersion.pointee as String, build: bundleVersion) as NSString
    return AppVersion.text(version: update.displayVersionString, build: update.versionString)
  }

  func formatBundleDisplayVersion(
    _ bundleDisplayVersion: String,
    withBundleVersion bundleVersion: String,
    matchingUpdate: SUAppcastItem?
  ) -> String {
    AppVersion.text(version: bundleDisplayVersion, build: bundleVersion)
  }
}
