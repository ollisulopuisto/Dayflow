import SwiftUI

enum TimelineScale {
  static let hourHeight: CGFloat = 168
}

enum TimelineCardLayout {
  static let iconLeadingInset: CGFloat = 16
  static let iconTextSpacing: CGFloat = 6
  static let faviconSize: CGFloat = 18
  static let faviconVerticalOffset: CGFloat = 0
  static let compactDurationThreshold: CGFloat = 13
  static let compactVerticalPadding: CGFloat = 0
  static let normalVerticalPadding: CGFloat = 6
  static let hoverScale: CGFloat = 1.005
  static let pressedScale: CGFloat = 0.992
}

enum TimelineTypography {
  static let cardTextFontSize: CGFloat = 16
  static let cardTextFontWeight: TimelineCardTextWeight = .regular
  static let timeLabelFontSize: CGFloat = 12

  static func cardSecondaryTextFontSize(for cardTextFontSize: CGFloat) -> CGFloat {
    max(8, cardTextFontSize - 3)
  }
}

enum TimelineCardTextWeight: String, CaseIterable, Identifiable {
  case regular
  case medium
  case semibold
  case bold

  var id: String { rawValue }

  var label: String {
    switch self {
    case .regular:
      return String(localized: "Reg")
    case .medium:
      return String(localized: "Med")
    case .semibold:
      return String(localized: "Semi")
    case .bold:
      return String(localized: "Bold")
    }
  }

  var fontWeight: Font.Weight {
    switch self {
    case .regular:
      return .regular
    case .medium:
      return .medium
    case .semibold:
      return .semibold
    case .bold:
      return .bold
    }
  }
}

/// Which cards are worth building while scrolling. Cards are absolutely positioned, so only the
/// scroll position is needed. It is quantized into buckets so state changes once per
/// `bucketSize` points of scrolling, not once per frame.
enum TimelineCardWindow {
  static let bucketSize: CGFloat = 300
  /// Extra space kept above and below the viewport so cards are there before they scroll in.
  static let margin: CGFloat = 300
  static let minimumViewportHeight: CGFloat = 800

  /// `layerMinY` is the cards layer top in the timeline pane: it goes negative as you scroll down.
  static func bucket(layerMinY: CGFloat) -> Int {
    Int((max(0, -layerMinY) / bucketSize).rounded(.down))
  }

  /// Week grid scroll offset derived from two "TimelinePane"-space measurements: the cards
  /// layer's top edge and the scroll viewport's top edge. At rest they coincide (offset 0);
  /// scrolling down moves the layer's pane-space top up by the scrolled amount. Pane-space
  /// frames are the geometry source that actually moves during scrolling on macOS: a
  /// ScrollView's own named coordinate space does not deliver offset changes to geometry
  /// readers in its content, which pinned the week card window to the top of the grid and
  /// dropped every card below the initial band.
  static func weekScrollOffset(cardsLayerTopInPane: CGFloat, viewportTopInPane: CGFloat)
    -> CGFloat
  {
    max(0, viewportTopInPane - cardsLayerTopInPane)
  }

  static func viewportHeight(windowContentHeight: CGFloat?) -> CGFloat {
    max(minimumViewportHeight, windowContentHeight ?? 0)
  }

  /// A band in layer coordinates. The bucket reads the offset from the layer's top in the pane,
  /// which is the real scroll offset minus the header above it (under 300 pt), so the band
  /// starts a margin early and runs a bucket plus two margins past the viewport.
  static func range(
    bucket: Int, viewportHeight: CGFloat, overscan: CGFloat = TimelineCardWindow.margin
  ) -> ClosedRange<CGFloat> {
    let top = CGFloat(bucket) * bucketSize - overscan
    return top...(top + viewportHeight + bucketSize + 2 * overscan)
  }

  static func isVisible(y: CGFloat, height: CGFloat, in range: ClosedRange<CGFloat>) -> Bool {
    y + height >= range.lowerBound && y <= range.upperBound
  }
}

/// Whether a full-width card overlaps the weekly-hours footer, by vertical span only.
/// Callers have already checked that the footer intersects the cards layer.
enum TimelineFooterOverlap {
  static func overlaps(cardY: CGFloat, height: CGFloat, footer: CGRect) -> Bool {
    cardY < footer.maxY && cardY + height > footer.minY
  }
}

/// The scroll position in `TimelineCardWindow` buckets.
///
/// A grid keeps this in `@State`, which holds the object without observing it. Only the
/// `TimelineScrollWindow` around the cards observes it, so scrolling rebuilds the cards near the
/// viewport and not the hour labels, grid lines and headers around them.
final class TimelineScrollBucket: ObservableObject {
  @Published private(set) var value = 0

  func move(to bucket: Int) {
    if bucket != value { value = bucket }
  }
}

struct TimelineScrollWindow<Content: View>: View {
  @ObservedObject private var bucket: TimelineScrollBucket
  private let content: (Int) -> Content

  init(bucket: TimelineScrollBucket, @ViewBuilder content: @escaping (Int) -> Content) {
    _bucket = ObservedObject(wrappedValue: bucket)
    self.content = content
  }

  var body: some View {
    content(bucket.value)
  }
}

/// Whether a card is under the "hours tracked" label in the footer.
///
/// It flips each time a card or a gap scrolls past the label. `MainView` owns it but must not
/// observe it, or every flip re-evaluates the whole window; `HiddenUnderCards` observes it.
final class TimelineFooterCover: ObservableObject {
  @Published private(set) var isCovered = false

  func update(_ covered: Bool) {
    if covered != isCovered { isCovered = covered }
  }
}

struct HiddenUnderCards: ViewModifier {
  @ObservedObject var cover: TimelineFooterCover

  func body(content: Content) -> some View {
    content.opacity(cover.isCovered ? 0 : 1)
  }
}
