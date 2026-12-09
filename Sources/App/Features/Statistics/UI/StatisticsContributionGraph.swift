import AppKit

struct StatisticsGraphBounds {
  let startDate: Date
  let endDate: Date
}

struct StatisticsGraphWeek: Identifiable {
  let startDate: Date
  let days: [StatisticsGraphDay]
  var id: Date { startDate }
}

struct StatisticsGraphDay: Identifiable {
  let date: Date
  let bucket: StatsDailyBucket?
  let intensity: Int
  let isOutsidePrimaryRange: Bool
  var id: Date { date }
  var isToday: Bool { Calendar.autoupdatingCurrent.isDateInToday(date) }
}

@MainActor
final class StatisticsContributionGraphView: NSView {
  private let weeks: [StatisticsGraphWeek]
  private let weekdaySymbols: [String]
  private let accentColor: NSColor

  private let verticalSpacing: CGFloat = 4
  private let weekdayColumnWidth: CGFloat = 24
  private let graphSpacing: CGFloat = 10
  private let monthRowHeight: CGFloat = 16
  private let monthToGridGap: CGFloat = 8
  private var toolTipDays: [StatisticsGraphDay] = []

  init(weeks: [StatisticsGraphWeek], weekdaySymbols: [String], accentColor: NSColor) {
    self.weeks = weeks
    self.weekdaySymbols = weekdaySymbols
    self.accentColor = accentColor
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    heightAnchor.constraint(equalToConstant: graphHeight).isActive = true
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
    guard bounds.width > weekdayColumnWidth + graphSpacing else { return }

    let layout = graphLayout(for: max(bounds.width - weekdayColumnWidth - graphSpacing, 0))
    let gridStartX = weekdayColumnWidth + graphSpacing
    let gridStartY = monthRowHeight + monthToGridGap

    // Draw weekday labels
    let weekdayParagraph = NSMutableParagraphStyle()
    weekdayParagraph.alignment = .right
    let labelAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
      .foregroundColor: NSColor.secondaryLabelColor,
      .paragraphStyle: weekdayParagraph,
    ]
    for (index, symbol) in weekdaySymbols.enumerated() where index.isMultiple(of: 2) {
      let y = gridStartY + CGFloat(index) * (layout.cellSize + layout.verticalSpacing)
      NSString(string: symbol).draw(
        in: CGRect(x: 0, y: y, width: weekdayColumnWidth, height: max(14, layout.cellSize)),
        withAttributes: labelAttrs
      )
    }

    // Draw month labels
    let monthParagraph = NSMutableParagraphStyle()
    monthParagraph.alignment = .left
    let monthAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
      .foregroundColor: NSColor.secondaryLabelColor,
      .paragraphStyle: monthParagraph,
    ]
    var monthX = gridStartX
    for segment in monthSegments {
      let width = segmentWidth(for: segment, layout: layout)
      if width >= 28 {
        NSString(string: segment.title).draw(
          in: CGRect(x: monthX, y: 0, width: width, height: monthRowHeight),
          withAttributes: monthAttrs
        )
      }
      monthX += width + layout.horizontalSpacing
    }

    // Draw week/day cells
    for (weekIndex, week) in weeks.enumerated() {
      let x = gridStartX + CGFloat(weekIndex) * (layout.cellSize + layout.horizontalSpacing)
      for (dayIndex, day) in week.days.enumerated() {
        let y = gridStartY + CGFloat(dayIndex) * (layout.cellSize + layout.verticalSpacing)
        let cellRect = CGRect(x: x, y: y, width: layout.cellSize, height: layout.cellSize)
        let path = NSBezierPath(roundedRect: cellRect, xRadius: 4, yRadius: 4)
        cellColor(for: day).setFill()
        path.fill()
        if day.isToday {
          accentColor.withAlphaComponent(0.4).setStroke()
          path.lineWidth = 1
          path.stroke()
        }
      }
    }
  }

  private func rebuildToolTips() {
    removeAllToolTips()
    toolTipDays.removeAll()
    guard bounds.width > weekdayColumnWidth + graphSpacing else { return }

    let layout = graphLayout(for: max(bounds.width - weekdayColumnWidth - graphSpacing, 0))
    let gridStartX = weekdayColumnWidth + graphSpacing
    let gridStartY = monthRowHeight + monthToGridGap

    for (weekIndex, week) in weeks.enumerated() {
      let x = gridStartX + CGFloat(weekIndex) * (layout.cellSize + layout.horizontalSpacing)
      for (dayIndex, day) in week.days.enumerated() {
        let y = gridStartY + CGFloat(dayIndex) * (layout.cellSize + layout.verticalSpacing)
        let cellRect = CGRect(x: x, y: y, width: layout.cellSize, height: layout.cellSize)
        toolTipDays.append(day)
        addToolTip(cellRect, owner: self, userData: UnsafeMutableRawPointer(bitPattern: toolTipDays.count))
      }
    }
  }

  private var monthSegments: [StatisticsGraphMonthSegment] {
    guard let first = weeks.first else { return [] }
    let formatter = DateFormatter()
    formatter.locale = Locale.autoupdatingCurrent
    formatter.dateFormat = "MMM"

    var segments: [StatisticsGraphMonthSegment] = []
    var currentMonth = Calendar.autoupdatingCurrent.component(.month, from: first.startDate)
    var currentStart = first.startDate
    var count = 0

    for week in weeks {
      let month = Calendar.autoupdatingCurrent.component(.month, from: week.startDate)
      if month != currentMonth {
        segments.append(StatisticsGraphMonthSegment(title: formatter.string(from: currentStart), weekCount: count, startDate: currentStart))
        currentMonth = month
        currentStart = week.startDate
        count = 0
      }
      count += 1
    }
    segments.append(StatisticsGraphMonthSegment(title: formatter.string(from: currentStart), weekCount: count, startDate: currentStart))
    return segments
  }

  private func segmentWidth(for segment: StatisticsGraphMonthSegment, layout: ContributionGraphLayout) -> CGFloat {
    let wc = CGFloat(max(segment.weekCount, 1))
    return wc * layout.cellSize + max(wc - 1, 0) * layout.horizontalSpacing
  }

  private var graphHeight: CGFloat {
    switch weeks.count {
    case ...16: return 168
    case 17...32: return 168
    case 33...56: return 156
    default: return 144
    }
  }

  private struct ContributionGraphLayout {
    let cellSize: CGFloat
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat
    let contentWidth: CGFloat
  }

  private func graphLayout(for width: CGFloat) -> ContributionGraphLayout {
    let wc = max(weeks.count, 1)
    let gaps = CGFloat(max(wc - 1, 0))
    let minSpacing = minimumHorizontalSpacing(for: wc)
    let fitted = floor((width - gaps * minSpacing) / CGFloat(wc))
    let cell = min(maximumCellSize(for: wc), max(minimumCellSize(for: wc), fitted))
    let contentWidth = CGFloat(wc) * cell + gaps * minSpacing
    if contentWidth > width {
      let compressedCell = min(cell, max(4, floor((width - gaps) / CGFloat(wc))))
      let spacing = gaps > 0 ? max(1, (width - CGFloat(wc) * compressedCell) / gaps) : 0
      return ContributionGraphLayout(cellSize: compressedCell, horizontalSpacing: spacing, verticalSpacing: verticalSpacing, contentWidth: width)
    }
    return ContributionGraphLayout(cellSize: cell, horizontalSpacing: minSpacing, verticalSpacing: verticalSpacing, contentWidth: contentWidth)
  }

  private func minimumCellSize(for wc: Int) -> CGFloat {
    switch wc {
    case ...16: return 18
    case 17...32: return 12
    case 33...56: return 8
    default: return 6
    }
  }

  private func maximumCellSize(for wc: Int) -> CGFloat {
    switch wc {
    case ...16: return 18
    case ...32: return 14
    case ...56: return 10
    default: return 8
    }
  }

  private func minimumHorizontalSpacing(for wc: Int) -> CGFloat {
    switch wc {
    case ...16: return 6
    case ...32: return 4
    default: return 3
    }
  }

  private func cellColor(for day: StatisticsGraphDay) -> NSColor {
    if day.isOutsidePrimaryRange { return NSColor.secondaryLabelColor.withAlphaComponent(0.04) }
    switch day.intensity {
    case 0: return NSColor.secondaryLabelColor.withAlphaComponent(0.08)
    case 1: return accentColor.withAlphaComponent(0.18)
    case 2: return accentColor.withAlphaComponent(0.34)
    case 3: return accentColor.withAlphaComponent(0.52)
    default: return accentColor.withAlphaComponent(0.78)
    }
  }

  private func tooltip(for day: StatisticsGraphDay) -> String {
    let date = DateFormatter.localizedString(from: day.date, dateStyle: .medium, timeStyle: .none)
    guard let b = day.bucket else { return "\(date)\nNo capture activity" }
    let df = DateComponentsFormatter()
    df.allowedUnits = b.recordedDurationMS >= 3_600_000 ? [.hour, .minute] : [.minute, .second]
    df.unitsStyle = .abbreviated
    let dur = df.string(from: TimeInterval(b.recordedDurationMS) / 1000) ?? "0s"
    let bytes = ByteCountFormatter.string(fromByteCount: b.captureBytesProduced, countStyle: .file)
    return "\(date)\nScreenshots: \(b.screenshotCount)\nRecordings: \(b.recordingCount)\nRecorded: \(dur)\nStorage: \(bytes)"
  }
}

extension StatisticsContributionGraphView: NSViewToolTipOwner {
  func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
    let index = Int(bitPattern: data) - 1
    guard toolTipDays.indices.contains(index) else { return "" }
    return tooltip(for: toolTipDays[index])
  }
}

private struct StatisticsGraphMonthSegment: Identifiable {
  let title: String
  let weekCount: Int
  let startDate: Date
  var id: Date { startDate }
}
