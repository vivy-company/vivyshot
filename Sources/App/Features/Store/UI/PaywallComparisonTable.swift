import AppKit
import Foundation

struct ComparisonFeature: Identifiable {
  let icon: String
  let title: String
  let free: ComparisonValue
  let pro: ComparisonValue

  var id: String { title }
}

enum ComparisonValue {
  case included(accessibilityLabel: String)
  case notIncluded(accessibilityLabel: String)
  case text(String, emphasized: Bool)
}

extension PaidFeature {
  static let paywallComparisonOrder: [PaidFeature] = [
    .microphoneAudioExport,
    .webcamOverlay,
    .keystrokeOverlay,
    .captureTransitions,
    .gifExport,
    .hevcExport,
    .sixtyFPSExport,
    .highQualityExport,
    .highBitrateExport,
    .statistics
  ]

  static func paywallComparisonFeatures(localizer: AppLocalizer) -> [ComparisonFeature] {
    paywallComparisonOrder.map { $0.paywallComparisonFeature(localizer: localizer) }
  }

  static var paywallComparisonFeatures: [ComparisonFeature] {
    paywallComparisonFeatures(localizer: AppLocalizer.shared)
  }

  var paywallComparisonFeature: ComparisonFeature {
    paywallComparisonFeature(localizer: AppLocalizer.shared)
  }

  func paywallComparisonFeature(localizer: AppLocalizer) -> ComparisonFeature {
    switch self {
    case .captureTransitions:
      return ComparisonFeature(
        icon: PaidFeature.captureTransitions.symbolName,
        title: PaidFeature.captureTransitions.comparisonTitle(localizer: localizer),
        free: .text(String(localized: "Preview", bundle: localizer.bundle), emphasized: false),
        pro: .included(accessibilityLabel: PaidFeature.captureTransitions.includedAccessibilityLabel(localizer: localizer))
      )
    case .hevcExport:
      return ComparisonFeature(
        icon: PaidFeature.hevcExport.symbolName,
        title: PaidFeature.hevcExport.comparisonTitle(localizer: localizer),
        free: .text("H.264", emphasized: false),
        pro: .text("H.264 + HEVC", emphasized: true)
      )
    case .sixtyFPSExport:
      return ComparisonFeature(
        icon: PaidFeature.sixtyFPSExport.symbolName,
        title: PaidFeature.sixtyFPSExport.comparisonTitle(localizer: localizer),
        free: .text("30 fps", emphasized: false),
        pro: .text("30/60 fps", emphasized: true)
      )
    case .highQualityExport:
      return ComparisonFeature(
        icon: PaidFeature.highQualityExport.symbolName,
        title: PaidFeature.highQualityExport.comparisonTitle(localizer: localizer),
        free: .text(String(localized: "Standard", bundle: localizer.bundle), emphasized: false),
        pro: .text(String(localized: "High", bundle: localizer.bundle), emphasized: true)
      )
    case .highBitrateExport:
      return ComparisonFeature(
        icon: PaidFeature.highBitrateExport.symbolName,
        title: PaidFeature.highBitrateExport.comparisonTitle(localizer: localizer),
        free: .text(String(localized: "Standard", bundle: localizer.bundle), emphasized: false),
        pro: .text(String(localized: "High bitrate", bundle: localizer.bundle), emphasized: true)
      )
    case .microphoneAudioExport, .webcamOverlay, .keystrokeOverlay, .gifExport, .statistics:
      return .paidOnly(self, localizer: localizer)
    }
  }

  func includedAccessibilityLabel(localizer: AppLocalizer) -> String {
    String(
      format: String(localized: "%@ included on Paid", bundle: localizer.bundle),
      comparisonTitle(localizer: localizer)
    )
  }

  var includedAccessibilityLabel: String {
    includedAccessibilityLabel(localizer: AppLocalizer.shared)
  }

  func notIncludedAccessibilityLabel(localizer: AppLocalizer) -> String {
    String(
      format: String(localized: "%@ not included on Free", bundle: localizer.bundle),
      comparisonTitle(localizer: localizer)
    )
  }

  var notIncludedAccessibilityLabel: String {
    notIncludedAccessibilityLabel(localizer: AppLocalizer.shared)
  }
}

extension ComparisonFeature {
  static func paidOnly(_ feature: PaidFeature, localizer: AppLocalizer) -> ComparisonFeature {
    ComparisonFeature(
      icon: feature.symbolName,
      title: feature.comparisonTitle(localizer: localizer),
      free: .notIncluded(accessibilityLabel: feature.notIncludedAccessibilityLabel(localizer: localizer)),
      pro: .included(accessibilityLabel: feature.includedAccessibilityLabel(localizer: localizer))
    )
  }
}

private enum ComparisonTableLayout {
  static let valueColumnWidth: CGFloat = 96
}

@MainActor
final class ComparisonTableView: NSView {
  private let rowsStack = NSStackView()
  private let gridOverlay = ComparisonTableGridOverlayView()

  init(rows: [ComparisonFeature], localizer: AppLocalizer) {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    rowsStack.orientation = .vertical
    rowsStack.alignment = .leading
    rowsStack.spacing = 0
    rowsStack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(rowsStack)

    let headerRow = makeRow(
      feature: makeHeaderCell(title: String(localized: "Feature", bundle: localizer.bundle), alignment: .left),
      free: makeHeaderCell(title: String(localized: "Free", bundle: localizer.bundle), alignment: .center),
      pro: makeHeaderCell(title: String(localized: "Paid", bundle: localizer.bundle), alignment: .center),
      isHeader: true
    )
    rowsStack.addArrangedSubview(headerRow)
    headerRow.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true

    addHorizontalSeparator()

    for (index, row) in rows.enumerated() {
      let rowView = makeRow(
        feature: makeFeatureCell(row),
        free: makeValueCell(row.free),
        pro: makeValueCell(row.pro),
        isHeader: false
      )
      rowsStack.addArrangedSubview(rowView)
      rowView.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true

      if index < rows.count - 1 {
        addHorizontalSeparator()
      }
    }

    gridOverlay.translatesAutoresizingMaskIntoConstraints = false
    addSubview(gridOverlay)

    NSLayoutConstraint.activate([
      rowsStack.leadingAnchor.constraint(equalTo: leadingAnchor),
      rowsStack.trailingAnchor.constraint(equalTo: trailingAnchor),
      rowsStack.topAnchor.constraint(equalTo: topAnchor),
      rowsStack.bottomAnchor.constraint(equalTo: bottomAnchor),
      gridOverlay.leadingAnchor.constraint(equalTo: leadingAnchor),
      gridOverlay.trailingAnchor.constraint(equalTo: trailingAnchor),
      gridOverlay.topAnchor.constraint(equalTo: topAnchor),
      gridOverlay.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  private func addHorizontalSeparator() {
    let divider = HairlineDividerView(height: 0.5, color: { NSColor.labelColor.withAlphaComponent(0.13) })
    rowsStack.addArrangedSubview(divider)
    divider.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
  }

  private func makeRow(feature: NSView, free: NSView, pro: NSView, isHeader: Bool) -> NSView {
    let verticalPadding: CGFloat = isHeader ? 6 : 4
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 0
    row.translatesAutoresizingMaskIntoConstraints = false

    let featureWrapper = NSView()
    featureWrapper.translatesAutoresizingMaskIntoConstraints = false
    feature.translatesAutoresizingMaskIntoConstraints = false
    featureWrapper.addSubview(feature)
    NSLayoutConstraint.activate([
      feature.leadingAnchor.constraint(equalTo: featureWrapper.leadingAnchor, constant: 8),
      feature.trailingAnchor.constraint(equalTo: featureWrapper.trailingAnchor, constant: -8),
      feature.topAnchor.constraint(equalTo: featureWrapper.topAnchor, constant: verticalPadding),
      feature.bottomAnchor.constraint(equalTo: featureWrapper.bottomAnchor, constant: -verticalPadding),
      feature.heightAnchor.constraint(greaterThanOrEqualToConstant: 20),
    ])

    let freeWrapper = makeColumnWrapper(free, verticalPadding: verticalPadding)
    let proWrapper = makeColumnWrapper(pro, verticalPadding: verticalPadding)

    row.addArrangedSubview(featureWrapper)
    row.addArrangedSubview(freeWrapper)
    row.addArrangedSubview(proWrapper)
    return row
  }

  private func makeColumnWrapper(_ child: NSView, verticalPadding: CGFloat) -> NSView {
    let wrapper = NSView()
    wrapper.translatesAutoresizingMaskIntoConstraints = false
    child.translatesAutoresizingMaskIntoConstraints = false
    wrapper.addSubview(child)
    NSLayoutConstraint.activate([
      wrapper.widthAnchor.constraint(equalToConstant: ComparisonTableLayout.valueColumnWidth),
      child.leadingAnchor.constraint(greaterThanOrEqualTo: wrapper.leadingAnchor, constant: 4),
      child.trailingAnchor.constraint(lessThanOrEqualTo: wrapper.trailingAnchor, constant: -4),
      child.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
      child.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: verticalPadding),
      child.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -verticalPadding),
      child.heightAnchor.constraint(greaterThanOrEqualToConstant: 20),
    ])
    return wrapper
  }

  private func makeHeaderCell(title: String, alignment: NSTextAlignment) -> NSView {
    AppKitUI.makeLabel(
      title.uppercased(),
      font: .systemFont(ofSize: 10.5, weight: .semibold),
      color: .secondaryLabelColor,
      alignment: alignment
    )
  }

  private func makeFeatureCell(_ feature: ComparisonFeature) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 7
    row.translatesAutoresizingMaskIntoConstraints = false

    let icon = AppKitUI.makeSymbolImageView(feature.icon, pointSize: 11, weight: .semibold, tintColor: .secondaryLabelColor)
    icon.widthAnchor.constraint(equalToConstant: 15).isActive = true

    let label = AppKitUI.makeLabel(
      feature.title,
      font: .systemFont(ofSize: 11.5, weight: .medium),
      color: .labelColor
    )
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    row.addArrangedSubview(icon)
    row.addArrangedSubview(label)
    return row
  }

  private func makeValueCell(_ value: ComparisonValue) -> NSView {
    switch value {
    case .included(let accessibilityLabel):
      let icon = AppKitUI.makeSymbolImageView(
        "checkmark",
        pointSize: 11,
        weight: .bold,
        tintColor: .controlAccentColor,
        accessibilityDescription: accessibilityLabel
      )
      icon.setAccessibilityLabel(accessibilityLabel)
      return icon
    case .notIncluded(let accessibilityLabel):
      let label = AppKitUI.makeLabel(
        "-",
        font: .systemFont(ofSize: 11, weight: .semibold),
        color: .tertiaryLabelColor,
        alignment: .center
      )
      label.setAccessibilityLabel(accessibilityLabel)
      return label
    case .text(let text, let emphasized):
      let label = AppKitUI.makeLabel(
        text,
        font: .systemFont(ofSize: 10.5, weight: emphasized ? .semibold : .regular),
        color: emphasized ? .labelColor : .secondaryLabelColor,
        alignment: .center
      )
      return label
    }
  }
}

private final class ComparisonTableGridOverlayView: NSView {
  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    guard let context = NSGraphicsContext.current?.cgContext else {
      return
    }
    let featureBoundary = bounds.width - (ComparisonTableLayout.valueColumnWidth * 2)
    let proBoundary = bounds.width - ComparisonTableLayout.valueColumnWidth

    context.setStrokeColor(NSColor.labelColor.withAlphaComponent(0.13).cgColor)
    context.setLineWidth(0.5)
    context.beginPath()
    context.move(to: CGPoint(x: featureBoundary, y: 0))
    context.addLine(to: CGPoint(x: featureBoundary, y: bounds.height))
    context.move(to: CGPoint(x: proBoundary, y: 0))
    context.addLine(to: CGPoint(x: proBoundary, y: bounds.height))
    context.strokePath()
  }
}
