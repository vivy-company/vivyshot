import AppKit

@MainActor
final class StatisticsMetricRowView: NSView {
  init(
    title: String,
    value: String,
    detail: String,
    systemImage: String,
    recentValues: [Double]? = nil
  ) {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 14
    row.translatesAutoresizingMaskIntoConstraints = false
    addSubview(row)

    let iconBg = AppKitCardView(
      cornerRadius: 10,
      borderWidth: 0,
      fillColor: { NSColor.secondaryLabelColor.withAlphaComponent(0.10) },
      borderColor: { .clear }
    )
    iconBg.translatesAutoresizingMaskIntoConstraints = false
    let icon = AppKitUI.makeSymbolImageView(systemImage, pointSize: 16, weight: .semibold, tintColor: .secondaryLabelColor)
    iconBg.addSubview(icon)
    NSLayoutConstraint.activate([
      iconBg.widthAnchor.constraint(equalToConstant: 34),
      iconBg.heightAnchor.constraint(equalToConstant: 34),
      icon.centerXAnchor.constraint(equalTo: iconBg.centerXAnchor),
      icon.centerYAnchor.constraint(equalTo: iconBg.centerYAnchor),
    ])

    let leftStack = NSStackView(views: [
      AppKitUI.makeLabel(title, font: .systemFont(ofSize: 13, weight: .medium), color: .labelColor),
      AppKitUI.makeWrappingLabel(detail, font: .systemFont(ofSize: 11), color: .secondaryLabelColor),
    ])
    leftStack.orientation = .vertical
    leftStack.alignment = .leading
    leftStack.spacing = 2
    leftStack.translatesAutoresizingMaskIntoConstraints = false

    let valueFont: NSFont = {
      let base = NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .semibold)
      if let descriptor = base.fontDescriptor.withDesign(.rounded),
         let rounded = NSFont(descriptor: descriptor, size: 13.5) {
        return rounded
      }
      return base
    }()
    let valueLabel = AppKitUI.makeLabel(value, font: valueFont, color: .labelColor, alignment: .right)
    valueLabel.setContentHuggingPriority(.required, for: .horizontal)

    let rightStack = NSStackView()
    rightStack.orientation = .vertical
    rightStack.alignment = .trailing
    rightStack.spacing = 8
    rightStack.translatesAutoresizingMaskIntoConstraints = false
    rightStack.addArrangedSubview(valueLabel)
    if let recentValues {
      rightStack.addArrangedSubview(StatisticsInlineBarChartView(values: recentValues))
    }

    row.addArrangedSubview(iconBg)
    row.addArrangedSubview(leftStack)
    row.addArrangedSubview(AppKitUI.makeSpacer())
    row.addArrangedSubview(rightStack)

    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor, constant: 2),
      row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }
}

@MainActor
final class StatisticsInsightPillView: NSView {
  init(title: String, value: String) {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let card = AppKitCardView(
      cornerRadius: 10,
      borderWidth: 0,
      fillColor: { NSColor.secondaryLabelColor.withAlphaComponent(0.08) },
      borderColor: { .clear }
    )
    card.translatesAutoresizingMaskIntoConstraints = false
    addSubview(card)

    let valueFont: NSFont = {
      let base = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
      if let descriptor = base.fontDescriptor.withDesign(.rounded),
         let rounded = NSFont(descriptor: descriptor, size: 12.5) {
        return rounded
      }
      return base
    }()

    let stack = NSStackView(views: [
      AppKitUI.makeLabel(title, font: .systemFont(ofSize: 11, weight: .medium), color: .secondaryLabelColor),
      AppKitUI.makeLabel(value, font: valueFont, color: .labelColor),
    ])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 2
    stack.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(stack)

    NSLayoutConstraint.activate([
      card.leadingAnchor.constraint(equalTo: leadingAnchor),
      card.trailingAnchor.constraint(equalTo: trailingAnchor),
      card.topAnchor.constraint(equalTo: topAnchor),
      card.bottomAnchor.constraint(equalTo: bottomAnchor),
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }
}

struct StatisticsRecentActivityDay: Identifiable {
  let date: Date
  let screenshotCount: Int64
  let recordingCount: Int64
  let recordedDurationMS: Int64
  let captureBytesProduced: Int64

  var id: Date { date }
  var totalCaptureCount: Int64 { screenshotCount + recordingCount }
}

@MainActor
final class StatisticsRecentActivityBarChartView: NSView {
  private let days: [StatisticsRecentActivityDay]
  private let accentColor: NSColor
  private var barRects: [(CGRect, StatisticsRecentActivityDay)] = []

  init(days: [StatisticsRecentActivityDay], accentColor: NSColor) {
    self.days = days
    self.accentColor = accentColor
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    heightAnchor.constraint(equalToConstant: 150).isActive = true

    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    let total = days.reduce(Int64(0)) { $0 + $1.totalCaptureCount }
    setAccessibilityLabel("Last 7 days activity, \(total.formatted()) total captures")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var isFlipped: Bool { true }

  override func layout() {
    super.layout()
    rebuildToolTips()
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    guard !days.isEmpty, bounds.width > 0, bounds.height > 40 else { return }

    let spacing: CGFloat = 8
    let count = CGFloat(days.count)
    let columnWidth = max(12, (bounds.width - spacing * max(0, count - 1)) / count)
    let maxCaptures = max(Double(days.map(\.totalCaptureCount).max() ?? 0), 1)
    let topLabelHeight: CGFloat = 14
    let bottomLabelHeight: CGFloat = 14
    let verticalGap: CGFloat = 6
    let availableBarHeight = max(12, bounds.height - topLabelHeight - bottomLabelHeight - verticalGap * 2)

    let weekdayFormatter = DateFormatter()
    weekdayFormatter.locale = .autoupdatingCurrent
    weekdayFormatter.dateFormat = "EEE"

    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center

    for (index, day) in days.enumerated() {
      let x = CGFloat(index) * (columnWidth + spacing)
      let value = Double(day.totalCaptureCount)
      let barHeight: CGFloat = value > 0
        ? max(12, availableBarHeight * CGFloat(value / maxCaptures))
        : 5

      let barY = topLabelHeight + verticalGap + (availableBarHeight - barHeight)
      let barRect = CGRect(x: x, y: barY, width: columnWidth, height: barHeight)

      let countText = day.totalCaptureCount.formatted()
      let countAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
        .foregroundColor: day.totalCaptureCount > 0 ? NSColor.labelColor : NSColor.secondaryLabelColor,
        .paragraphStyle: paragraph,
      ]
      NSString(string: countText).draw(
        in: CGRect(x: x, y: barY - verticalGap - topLabelHeight, width: columnWidth, height: topLabelHeight),
        withAttributes: countAttrs
      )

      let fillColor = day.totalCaptureCount > 0
        ? accentColor.withAlphaComponent(0.74)
        : NSColor.secondaryLabelColor.withAlphaComponent(0.12)
      let path = NSBezierPath(roundedRect: barRect, xRadius: 6, yRadius: 6)
      fillColor.setFill()
      path.fill()

      let weekday = weekdayFormatter.string(from: day.date)
      let weekdayAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 10, weight: .medium),
        .foregroundColor: NSColor.secondaryLabelColor,
        .paragraphStyle: paragraph,
      ]
      NSString(string: weekday).draw(
        in: CGRect(x: x, y: bounds.height - bottomLabelHeight, width: columnWidth, height: bottomLabelHeight),
        withAttributes: weekdayAttrs
      )
    }
  }

  private func rebuildToolTips() {
    removeAllToolTips()
    barRects.removeAll()
    guard !days.isEmpty, bounds.width > 0 else { return }

    let spacing: CGFloat = 8
    let count = CGFloat(days.count)
    let columnWidth = max(12, (bounds.width - spacing * max(0, count - 1)) / count)
    for (index, day) in days.enumerated() {
      let x = CGFloat(index) * (columnWidth + spacing)
      let rect = CGRect(x: x, y: 0, width: columnWidth, height: bounds.height)
      barRects.append((rect, day))
      addToolTip(rect, owner: self, userData: UnsafeMutableRawPointer(bitPattern: index + 1))
    }
  }

  private func tooltip(for day: StatisticsRecentActivityDay) -> String {
    let date = StatisticsFormatting.formatDate(day.date)
    return "\(date)\nScreenshots: \(day.screenshotCount)\nRecordings: \(day.recordingCount)\nRecorded: \(StatisticsFormatting.formatDuration(day.recordedDurationMS))\nStorage: \(StatisticsFormatting.formatBytes(day.captureBytesProduced))"
  }
}

extension StatisticsRecentActivityBarChartView: NSViewToolTipOwner {
  func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
    let index = Int(bitPattern: data) - 1
    guard days.indices.contains(index) else { return "" }
    return tooltip(for: days[index])
  }
}

@MainActor
final class StatisticsActivitySummaryRowView: NSView {
  init(totalCaptures: String, activeDays: String, busiestDay: String) {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let row = NSStackView(views: [
      Self.makeSummaryPill(title: "Captures", value: totalCaptures),
      Self.makeSummaryPill(title: "Active Days", value: activeDays),
      Self.makeSummaryPill(title: "Busiest Day", value: busiestDay),
    ])
    row.orientation = .horizontal
    row.alignment = .top
    row.distribution = .fillEqually
    row.spacing = 12
    row.translatesAutoresizingMaskIntoConstraints = false
    addSubview(row)

    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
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
      AppKitUI.makeLabel(value, font: .systemFont(ofSize: 11), color: .labelColor),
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

private final class StatisticsInlineBarChartView: NSView {
  private let values: [Double]

  init(values: [Double]) {
    self.values = values
    let width = CGFloat(values.count) * 5 + CGFloat(max(0, values.count - 1)) * 3
    super.init(frame: CGRect(x: 0, y: 0, width: width, height: 22))
    translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      widthAnchor.constraint(equalToConstant: max(5, width)),
      heightAnchor.constraint(equalToConstant: 22),
    ])
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    let maxValue = max(values.max() ?? 0, 1)
    for (index, value) in values.enumerated() {
      let x = CGFloat(index) * 8
      let height = max(3, CGFloat((value / maxValue) * 22))
      let rect = CGRect(x: x, y: 0, width: 5, height: height)
      let color = value > 0
        ? NSColor.controlAccentColor.withAlphaComponent(0.72)
        : NSColor.secondaryLabelColor.withAlphaComponent(0.12)
      color.setFill()
      NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
    }
  }
}
