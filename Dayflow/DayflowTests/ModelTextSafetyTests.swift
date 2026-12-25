import XCTest

@testable import Dayflow

/// Text a model wrote can be steered by whatever was on screen, so nothing in it may reach the
/// network or open something on the Mac by itself.
final class ModelTextSafetyTests: XCTestCase {
  func testIconsAskOnlyForTheRegisteredDomain() {
    let expected: [(host: String, domain: String?)] = [
      ("example.com", "example.com"),
      ("Private-Text.example.com", "example.com"),
      ("a.b.example.co.uk", "example.co.uk"),
      ("docs.google.com", "docs.google.com"),
      ("private.docs.google.com", "docs.google.com"),
      // Nothing outside should learn about these.
      ("localhost", nil),
      ("wiki.internal", nil),
      ("studio.local", nil),
      ("studio.tailnet.ts.net", nil),
      ("192.168.1.20", nil),
      ("8.8.8.8", nil),
      ("private text.com", nil),
      ("user@example.com", nil),
      ("example..com", nil),
      ("", nil),
    ]
    for item in expected {
      XCTAssertEqual(FaviconService.iconDomain(for: item.host), item.domain, item.host)
    }
  }

  func testIconsNeedInternetAccessAndNeverContactTheSite() {
    XCTAssertNil(FaviconService.iconURL(forDomain: "example.com", scope: .localhostOnly))
    XCTAssertNil(FaviconService.iconURL(forDomain: "example.com", scope: .localNetwork))
    let url = FaviconService.iconURL(forDomain: "example.com", scope: .anyNetwork)
    XCTAssertEqual(url?.host, "www.google.com")
  }

  func testCardLinksOpenOnlyWebPages() throws {
    let text = try AttributedString(
      markdown: "[page](https://example.com) [file](file:///etc/hosts) [app](dayflow://stop)")
    let cleaned = CardLinks.keepingWebLinks(text)
    let links = cleaned.runs.compactMap { run in run.link?.absoluteString }
    XCTAssertEqual(links, ["https://example.com"])
    XCTAssertEqual(String(cleaned.characters), "page file app")
  }

  func testModelRequestsObeyTheNetworkSetting() {
    let classes = LLMURLSession.shared.configuration.protocolClasses ?? []
    XCTAssertTrue(classes.contains { $0 == NetworkBlockingURLProtocol.self })
  }
}
