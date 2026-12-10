import AppKit

enum StatisticsOverviewMetric: String, CaseIterable, Identifiable, Hashable {
  case screenshots
  case recordings
  case recordingTime
  case storage

  var id: String { rawValue }

  var title: String {
    switch self {
    case .screenshots: return "Total Screenshots"
    case .recordings: return "Total Recordings"
    case .recordingTime: return "Total Recording Time"
    case .storage: return "Storage Produced"
    }
  }

  var menuTitle: String {
    switch self {
    case .screenshots: return "Screenshots"
    case .recordings: return "Recordings"
    case .recordingTime: return "Recording Time"
    case .storage: return "Storage"
    }
  }

  var sectionTitle: String {
    switch self {
    case .screenshots: return "Screenshots"
    case .recordings: return "Recordings"
    case .recordingTime: return "Recording Time"
    case .storage: return "Storage"
    }
  }

  var subtitle: String {
    switch self {
    case .screenshots: return "All screenshots captured on this Mac across the selected range."
    case .recordings: return "Completed video recordings across the selected range."
    case .recordingTime: return "Recorded duration from finished capture sessions."
    case .storage: return "Estimated disk output created by captures in the selected range."
    }
  }

  var systemImage: String {
    switch self {
    case .screenshots: return "camera"
    case .recordings: return "record.circle"
    case .recordingTime: return "timer"
    case .storage: return "internaldrive"
    }
  }

  var totalLabel: String {
    switch self {
    case .screenshots: return "Screenshots"
    case .recordings: return "Recordings"
    case .recordingTime: return "Recorded"
    case .storage: return "Produced"
    }
  }

  var peakLabel: String {
    switch self {
    case .screenshots: return "Most Screenshots"
    case .recordings: return "Most Recordings"
    case .recordingTime: return "Longest Day"
    case .storage: return "Largest Day"
    }
  }

  var isCountMetric: Bool {
    switch self {
    case .screenshots, .recordings: return true
    case .recordingTime, .storage: return false
    }
  }

  func value(for bucket: StatsDailyBucket) -> Double {
    switch self {
    case .screenshots: return Double(bucket.screenshotCount)
    case .recordings: return Double(bucket.recordingCount)
    case .recordingTime: return Double(bucket.recordedDurationMS)
    case .storage: return Double(bucket.captureBytesProduced)
    }
  }

  func formatValue(_ value: Double) -> String {
    switch self {
    case .screenshots, .recordings: return Int64(value.rounded()).formatted()
    case .recordingTime: return StatisticsFormatting.formatDuration(Int64(value.rounded()))
    case .storage: return StatisticsFormatting.formatBytes(Int64(value.rounded()))
    }
  }

  func formatYAxisValue(_ value: Double) -> String {
    switch self {
    case .screenshots, .recordings: return Int(value.rounded()).formatted()
    case .recordingTime: return StatisticsFormatting.formatDuration(Int64(value.rounded()))
    case .storage: return StatisticsFormatting.formatBytes(Int64(value.rounded()))
    }
  }

  func peakSummary(for point: StatisticsMetricDetailPoint) -> String {
    let date = StatisticsFormatting.formatDate(point.date)
    switch self {
    case .screenshots:
      let c = Int64(point.value.rounded())
      return "\(date) \u{2022} \(c.formatted())"
    case .recordings:
      let c = Int64(point.value.rounded())
      return "\(date) \u{2022} \(c.formatted()) \(c == 1 ? "recording" : "recordings")"
    case .recordingTime, .storage:
      return "\(date) \u{2022} \(formatValue(point.value))"
    }
  }
}

struct StatisticsMetricDetailPoint: Identifiable {
  let date: Date
  let value: Double
  var id: Date { date }
}

@MainActor
final class StatisticsMetricDetailPanelView: NSView {
  init(
    metric: StatisticsOverviewMetric,
    dashboardData: StatisticsDashboard,
    selectedRange: StatisticsGraphRange,
    accentColor: NSColor,
    localizer: AppLocalizer
  ) {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let bounds = statisticsGraphBounds(for: selectedRange, dashboardData: dashboardData)
    let calendar = Calendar.autoupdatingCurrent
    let byKey = Dictionary(uniqueKeysWithValues: dashboardData.dailyBuckets.map { ($0.day.yyyyMMdd, $0) })
    var points: [StatisticsMetricDetailPoint] = []
    var current = bounds.startDate
    while current <= bounds.endDate {
      let key = StatisticsFormatting.dayKey(for: current, calendar: calendar)
      let value = byKey[key].map(metric.value(for:)) ?? 0
      points.append(StatisticsMetricDetailPoint(date: current, value: value))
      current = calendar.date(byAdding: .day, value: 1, to: current) ?? current.addingTimeInterval(86_400)
      if points.count > 5_000 { break }
    }

    let hasData = points.contains { $0.value > 0 }
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)

    if hasData {
      let chartView = StatisticsMetricDetailChartView(metric: metric, points: points, accentColor: accentColor)
      stack.addArrangedSubview(chartView)
      chartView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

      let totalValue = points.reduce(0) { $0 + $1.value }
      let activeDays = points.reduce(into: 0) { if $1.value > 0 { $0 += 1 } }
      let peakPoint = points.filter { $0.value > 0 }.max { $0.value < $1.value }

      let summaryRow = Self.makeSummaryRow(
        totalTitle: metric.totalLabel,
        totalValue: metric.formatValue(totalValue),
        activeDays: activeDays.formatted(),
        peakTitle: metric.peakLabel,
        peakValue: peakPoint.map { metric.peakSummary(for: $0) } ?? localizer.string("No activity yet")
      )
      stack.addArrangedSubview(summaryRow)
      summaryRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    } else {
      let empty = AppKitUI.makeContentUnavailableView(
        symbol: metric.systemImage,
        title: localizer.string("No data in this range"),
        description: localizer.string("Try a wider range or create a few more captures to build this chart.")
      )
      stack.addArrangedSubview(empty)
      empty.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor),
      stack.topAnchor.constraint(equalTo: topAnchor),
      stack.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  private static func makeSummaryRow(
    totalTitle: String,
    totalValue: String,
    activeDays: String,
    peakTitle: String,
    peakValue: String
  ) -> NSView {
    let pills = [
      makeSummaryPill(title: totalTitle, value: totalValue),
      makeSummaryPill(title: "Active Days", value: activeDays),
      makeSummaryPill(title: peakTitle, value: peakValue),
    ]
    let row = NSStackView(views: pills)
    row.orientation = .horizontal
    row.alignment = .top
    row.distribution = .fillEqually
    row.spacing = 12
    row.translatesAutoresizingMaskIntoConstraints = false
    // `.fillEqually` only equalizes widths; force equal heights so cards
    // with wrapped values (e.g. "Longest Day") match the tallest card.
    NSLayoutConstraint.activate(
      pills.dropFirst().map { $0.heightAnchor.constraint(equalTo: pills[0].heightAnchor) }
    )
    return row
  }

  private static func makeSummaryPill(title: String, value: String) -> NSView {
    let card = AppKitCardView(
      cornerRadius: 10,
      borderWidth: 0,
      fillColor: { NSColor.secondaryLabelColor.withAlphaComponent(0.08) },
      borderColor: { .clear }
    )
    card.translatesAutoresizingMaskIntoConstraints = false

    let stack = NSStackView(views: [
      AppKitUI.makeLabel(title, font: .systemFont(ofSize: 11, weight: .medium), color: .secondaryLabelColor),
      AppKitUI.makeWrappingLabel(value, font: .systemFont(ofSize: 11), color: .labelColor),
    ])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 2
    stack.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(stack)

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),
    ])
    return card
  }
}

/// Pure AppKit / CoreGraphics bar chart for metric detail drilldowns.
@MainActor
private final class StatisticsMetricDetailChartView: NSView {
  /// Picks an evenly spaced, human-friendly axis scale so Y-axis labels land
  /// on round numbers (e.g. 0, 2, 4, 6, 8) instead of arbitrary fractions of
  /// the raw data maximum (which previously produced labels like 0, 2, 4, 5, 7).
  private static func axisScale(dataMax: Double, metric: StatisticsOverviewMetric, preferredTicks: Int = 4) -> (maxValue: Double, step: Double) {
    let fallbackStep: Double = metric.isCountMetric ? 1 : 60_000
    guard dataMax > 0 else {
      return (fallbackStep * Double(preferredTicks), fallbackStep)
    }
    let roughStep = dataMax / Double(preferredTicks + 1)
    let magnitude = pow(10, floor(log10(roughStep)))
    let step = [1.0, 2.0, 2.5, 5.0, 10.0]
      .map { $0 * magnitude }
      .first { $0 >= roughStep }
      ?? 10 * magnitude
    let normalizedStep = metric.isCountMetric ? max(step, 1) : step
    let steps = max(1, Int(ceil(dataMax / normalizedStep)))
    return (Double(steps) * normalizedStep, normalizedStep)
  }

  private let metric: StatisticsOverviewMetric
  private let points: [StatisticsMetricDetailPoint]
  private let accentColor: NSColor

  private let leftAxisWidth: CGFloat = 52
  private let bottomAxisHeight: CGFloat = 20
  private let topPadding: CGFloat = 10
  private let rightPadding: CGFloat = 8

  init(metric: StatisticsOverviewMetric, points: [StatisticsMetricDetailPoint], accentColor: NSColor) {
    self.metric = metric
    self.points = points
    self.accentColor = accentColor
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    heightAnchor.constraint(equalToConstant: 180).isActive = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    guard bounds.width > leftAxisWidth + rightPadding + 10,
          bounds.height > bottomAxisHeight + topPadding + 10,
          !points.isEmpty
    else {
      return
    }

    let plotRect = CGRect(
      x: leftAxisWidth,
      y: bottomAxisHeight,
      width: bounds.width - leftAxisWidth - rightPadding,
      height: bounds.height - bottomAxisHeight - topPadding
    )

    // Plot area background
    let plotPath = NSBezierPath(roundedRect: plotRect, xRadius: 10, yRadius: 10)
    NSColor.secondaryLabelColor.withAlphaComponent(0.05).setFill()
    plotPath.fill()

    let dataMax = points.map(\.value).max() ?? 0
    let scale = Self.axisScale(dataMax: dataMax, metric: metric)
    let maxValue = scale.maxValue
    let tickCount = max(1, Int((maxValue / scale.step).rounded()))
    let yParagraph = NSMutableParagraphStyle()
    yParagraph.alignment = .right
    let axisAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 10),
      .foregroundColor: NSColor.secondaryLabelColor,
      .paragraphStyle: yParagraph,
    ]

    // Horizontal gridlines and Y-axis labels
    let gridColor = NSColor.quaternaryLabelColor
    for i in 0...tickCount {
      let fraction = CGFloat(i) / CGFloat(tickCount)
      let y = plotRect.minY + plotRect.height * fraction
      let tickValue = maxValue * Double(fraction)

      if i > 0 && i < tickCount {
        gridColor.setStroke()
        let line = NSBezierPath()
        line.lineWidth = 0.5
        line.move(to: CGPoint(x: plotRect.minX, y: y))
        line.line(to: CGPoint(x: plotRect.maxX, y: y))
        line.stroke()
      }

      let labelText = metric.formatYAxisValue(tickValue)
      NSString(string: labelText).draw(
        in: CGRect(x: 0, y: y - 6, width: leftAxisWidth - 6, height: 13),
        withAttributes: axisAttrs
      )
    }

    // Month vertical gridlines & X-axis labels
    let calendar = Calendar.autoupdatingCurrent
    let monthFormatter = DateFormatter()
    monthFormatter.locale = .autoupdatingCurrent
    monthFormatter.dateFormat = "MMM"
    let xParagraph = NSMutableParagraphStyle()
    xParagraph.alignment = .left
    let xAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 10),
      .foregroundColor: NSColor.secondaryLabelColor,
      .paragraphStyle: xParagraph,
    ]

    let count = CGFloat(points.count)
    let slotWidth = plotRect.width / max(1, count)
    var lastMonth: Int?
    var lastLabelMaxX: CGFloat = -.infinity

    for (index, point) in points.enumerated() {
      let month = calendar.component(.month, from: point.date)
      if month != lastMonth {
        lastMonth = month
        let x = plotRect.minX + CGFloat(index) * slotWidth
        if index > 0 {
          gridColor.setStroke()
          let line = NSBezierPath()
          line.lineWidth = 0.5
          line.move(to: CGPoint(x: x, y: plotRect.minY))
          line.line(to: CGPoint(x: x, y: plotRect.maxY))
          line.stroke()
        }
        if x >= lastLabelMaxX + 4 {
          let label = monthFormatter.string(from: point.date)
          NSString(string: label).draw(
            in: CGRect(x: x, y: 2, width: 36, height: 14),
            withAttributes: xAttrs
          )
          lastLabelMaxX = x + 32
        }
      }
    }

    // Bars clipped to plot area
    NSGraphicsContext.saveGraphicsState()
    plotPath.addClip()

    let barWidth = max(1.5, slotWidth * 0.72)
    let barOffset = (slotWidth - barWidth) * 0.5
    let gradient = NSGradient(
      starting: accentColor.withAlphaComponent(0.95),
      ending: accentColor.withAlphaComponent(0.65)
    )

    for (index, point) in points.enumerated() where point.value > 0 {
      let height = max(2, plotRect.height * CGFloat(point.value / maxValue))
      let x = plotRect.minX + CGFloat(index) * slotWidth + barOffset
      let barRect = CGRect(x: x, y: plotRect.minY, width: barWidth, height: height)
      let barPath = NSBezierPath(roundedRect: barRect, xRadius: min(3, barWidth * 0.5), yRadius: min(3, barWidth * 0.5))
      if let gradient {
        gradient.draw(in: barPath, angle: -90)
      } else {
        accentColor.setFill()
        barPath.fill()
      }
    }

    NSGraphicsContext.restoreGraphicsState()
  }
}
