import Charts
import SwiftUI

struct WeeklyContextChartsSection: View {
  let snapshot: WeeklyContextChartsSnapshot
  let width: CGFloat

  init(snapshot: WeeklyContextChartsSnapshot, width: CGFloat = 958) {
    self.snapshot = snapshot
    self.width = width
  }

  private enum Design {
    static let height: CGFloat = 300
    static let footerHeight: CGFloat = 58
    static let cornerRadius: CGFloat = 6
    static let horizontalPadding: CGFloat = 24
    static let topPadding: CGFloat = 16
    static let legendSpacing: CGFloat = 34
    static let chartHeight: CGFloat = 104
    static let titleSpacing: CGFloat = 14
    static let chartTopSpacing: CGFloat = 12
    static let xAxisTopSpacing: CGFloat = 8
    static let lineWidth: CGFloat = 2
    static let pointSize: CGFloat = 42
    static let borderColor = WeeklyPalette.cardBorder
    // "After" uses the dark-adjusted context card fill; "Before" keeps the
    // shipped strong card fill.
    @MainActor static var backgroundColor: Color {
      StylePreview.shared.showAfter
        ? WeeklyPalette.contextCardFill : WeeklyPalette.cardFillStrong
    }
    // The card fill is translucent, so stacking more fills on the chart and
    // footer sections compounds their opacity over the card-level fill. In the
    // refreshed style the chart section stays clear so the single card-level
    // fill shows through; the footer uses the shared (tunable) footer fill.
    @MainActor static var chartSectionBackgroundColor: Color {
      StylePreview.shared.showAfter ? .clear : WeeklyPalette.cardFillStrong
    }
    @MainActor static var footerBackgroundColor: Color { WeeklyPalette.footerSectionFill }
    static let axisColor = WeeklyPalette.axis
    static let labelColor = WeeklyPalette.text
  }

  private var chartWidth: CGFloat {
    max(320, width - Design.horizontalPadding * 2)
  }

  private var series: [WeeklyContextLineSeries] {
    [
      WeeklyContextLineSeries(
        id: "distractions",
        label: String(localized: "Number of times distracted"),
        colorHex: "FF8A8A",
        values: snapshot.comparison.days.map(\.distracted)
      ),
      WeeklyContextLineSeries(
        id: "context-shifts",
        label: String(localized: "Number of context shifts"),
        colorHex: "A78CFF",
        values: snapshot.comparison.days.map(\.shifts)
      ),
    ]
  }

  private var yDomain: ClosedRange<Double> {
    let maxValue = series.flatMap(\.values).max() ?? 0
    return 0...Double(max(maxValue + 2, 4))
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: Design.chartTopSpacing) {
        Text("Context shift and distractions comparison")
          .font(.custom("InstrumentSerif-Regular", size: 20))
          .foregroundStyle(WeeklyPalette.title)
          .lineLimit(1)
          .minimumScaleFactor(0.82)
          .padding(.bottom, Design.titleSpacing - Design.chartTopSpacing)

        legend
        chartColumn
      }
      .padding(.top, Design.topPadding)
      .padding(.horizontal, Design.horizontalPadding)
      .frame(width: width, height: Design.height - Design.footerHeight, alignment: .topLeading)
      .background(Design.chartSectionBackgroundColor)
      .overlay(alignment: .bottom) {
        Rectangle()
          .fill(WeeklyPalette.cardBorder)
          .frame(height: 1)
      }

      footer
    }
    .frame(width: width, height: Design.height, alignment: .topLeading)
    .background(Design.backgroundColor)
    .clipShape(RoundedRectangle(cornerRadius: Design.cornerRadius, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: Design.cornerRadius, style: .continuous)
        .stroke(Design.borderColor, lineWidth: 1)
    )
  }

  private var legend: some View {
    HStack(spacing: Design.legendSpacing) {
      ForEach(series) { item in
        HStack(spacing: 6) {
          Circle()
            .fill(Color(hex: item.colorHex))
            .frame(width: 10, height: 10)

          Text(item.label)
            .font(.custom("Figtree-Regular", size: 12))
            .foregroundStyle(Design.labelColor)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
        }
      }
    }
  }

  private var chartColumn: some View {
    VStack(alignment: .leading, spacing: Design.xAxisTopSpacing) {
      Text("Count")
        .font(.custom("Figtree-Regular", size: 12))
        .foregroundStyle(Design.labelColor)

      lineChart

      HStack {
        ForEach(snapshot.comparison.days) { day in
          Text(day.day)
            .font(.custom("Figtree-Regular", size: 12))
            .foregroundStyle(Design.labelColor)

          if day.id != snapshot.comparison.days.last?.id {
            Spacer(minLength: 0)
          }
        }
      }
      .frame(width: chartWidth, alignment: .leading)
    }
  }

  private var lineChart: some View {
    Chart {
      ForEach(series) { item in
        ForEach(Array(item.values.enumerated()), id: \.offset) { index, value in
          LineMark(
            x: .value("Day", index),
            y: .value("Count", value),
            series: .value("Series", item.id)
          )
          .interpolationMethod(.catmullRom)
          .lineStyle(StrokeStyle(lineWidth: Design.lineWidth))
          .foregroundStyle(Color(hex: item.colorHex))

          PointMark(
            x: .value("Day", index),
            y: .value("Count", value)
          )
          .symbolSize(Design.pointSize)
          .foregroundStyle(Color(hex: item.colorHex))
        }
      }
    }
    .chartXScale(domain: 0...Double(max(snapshot.comparison.days.count - 1, 0)))
    .chartYScale(domain: yDomain)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartPlotStyle { plotArea in
      plotArea
        .background(Color.clear)
        .overlay(alignment: .leading) {
          GeometryReader { proxy in
            Path { path in
              path.move(to: CGPoint(x: 0, y: 0))
              path.addLine(to: CGPoint(x: 0, y: proxy.size.height))
              path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height))
            }
            .stroke(Design.axisColor, lineWidth: 1)
          }
        }
    }
    .frame(width: chartWidth, height: Design.chartHeight)
  }

  private var footer: some View {
    HStack(alignment: .top, spacing: 8) {
      Circle()
        .fill(Color(hex: "F5AD41"))
        .frame(width: 10, height: 10)
        .padding(.top, 4)

      Text(snapshot.comparison.insight)
        .font(.custom("Figtree-Regular", size: 14))
        .foregroundStyle(WeeklyPalette.text)
        .lineLimit(2)
        .minimumScaleFactor(0.82)

      Spacer(minLength: 0)
    }
    .padding(.horizontal, 24)
    .frame(width: width, height: Design.footerHeight, alignment: .center)
    .background(Design.footerBackgroundColor)
  }
}

private struct WeeklyContextLineSeries: Identifiable {
  let id: String
  let label: String
  let colorHex: String
  let values: [Int]
}

struct WeeklyContextChartsSnapshot {
  let distribution: WeeklyContextDistributionSnapshot
  let comparison: WeeklyContextComparisonSnapshot

  static let figmaPreview = WeeklyContextChartsSnapshot(
    distribution: .figmaPreview,
    comparison: .figmaPreview
  )
}

struct WeeklyContextDistributionSnapshot {
  let days: [String]
  let start: String
  let end: String
  let events: [WeeklyContextDistributionEvent]

  static let figmaPreview = WeeklyContextDistributionSnapshot(
    days: ["Mon", "Tue", "Wed", "Thur", "Fri", "Sat", "Sun"],
    start: "10:00",
    end: "18:00",
    events: [
      .init(day: "Mon", kind: .context, time: "10:45"),
      .init(day: "Mon", kind: .distraction, time: "11:55"),
      .init(day: "Mon", kind: .context, time: "13:55"),
      .init(day: "Mon", kind: .distraction, time: "15:08"),
      .init(day: "Mon", kind: .context, time: "16:40"),
      .init(day: "Tue", kind: .context, time: "12:55"),
      .init(day: "Tue", kind: .distraction, time: "14:45"),
      .init(day: "Tue", kind: .context, time: "15:50"),
      .init(day: "Wed", kind: .distraction, time: "10:55"),
      .init(day: "Wed", kind: .context, time: "11:45"),
      .init(day: "Wed", kind: .distraction, time: "13:20"),
      .init(day: "Wed", kind: .context, time: "14:55"),
      .init(day: "Wed", kind: .distraction, time: "15:55"),
      .init(day: "Thu", kind: .distraction, time: "11:20"),
      .init(day: "Thu", kind: .context, time: "14:15"),
      .init(day: "Thu", kind: .distraction, time: "16:18"),
      .init(day: "Fri", kind: .context, time: "10:28"),
      .init(day: "Fri", kind: .distraction, time: "11:55"),
      .init(day: "Fri", kind: .distraction, time: "14:20"),
      .init(day: "Fri", kind: .context, time: "16:58"),
      .init(day: "Sat", kind: .context, time: "12:10"),
      .init(day: "Sun", kind: .distraction, time: "15:35"),
    ]
  )
}

struct WeeklyContextDistributionEvent: Identifiable {
  let id = UUID()
  let day: String
  let kind: WeeklyContextEventKind
  let time: String
}

enum WeeklyContextEventKind {
  case context
  case distraction
}

struct WeeklyContextComparisonSnapshot {
  let days: [WeeklyContextComparisonDay]
  let insight: String

  static let figmaPreview = WeeklyContextComparisonSnapshot(
    days: [
      .init(day: "Mon", distracted: 12, shifts: 15),
      .init(day: "Tue", distracted: 8, shifts: 10),
      .init(day: "Wed", distracted: 16, shifts: 28),
      .init(day: "Thur", distracted: 12, shifts: 5),
      .init(day: "Fri", distracted: 3, shifts: 10),
      .init(day: "Sat", distracted: 12, shifts: 12),
      .init(day: "Sun", distracted: 6, shifts: 8),
    ],
    insight:
      String(
        localized: "Tue had the most interruptions, with 22 context shifts and 53 distractions.")
  )
}

struct WeeklyContextComparisonDay: Identifiable {
  let id = UUID()
  let day: String
  let distracted: Int
  let shifts: Int
}

#Preview("Context Charts", traits: .fixedLayout(width: 958, height: 427)) {
  WeeklyContextChartsSection(snapshot: .figmaPreview)
    .padding(24)
    .background(WeeklyPalette.canvas)
}
