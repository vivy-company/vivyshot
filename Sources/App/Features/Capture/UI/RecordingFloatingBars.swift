import AppKit

/// Floating control shown during long scrolling screenshot capture.
@MainActor
final class StitchRecordingFloatingBarView: NSView {
  private let glassContainer: FloatingGlassContainerView

  init(onStop: @escaping () -> Void) {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 4
    row.translatesAutoresizingMaskIntoConstraints = false

    let recIcon = AppKitUI.makeSymbolImageView("record.circle.fill", pointSize: 12, weight: .semibold, tintColor: .systemRed)
    NSLayoutConstraint.activate([
      recIcon.widthAnchor.constraint(equalToConstant: 18),
      recIcon.heightAnchor.constraint(equalToConstant: 18),
    ])

    let label = AppKitUI.makeLabel("Scrolling", font: .systemFont(ofSize: 12, weight: .semibold), color: .labelColor)
    let separator = ToolbarSeparatorView(color: NSColor.labelColor.withAlphaComponent(0.16), height: 20)
    let stopButton = HoverTooltipIconButton(
      symbol: "stop.circle.fill",
      help: "Stop scrolling capture",
      isSelected: false,
      size: CGSize(width: 26, height: 24),
      cornerRadius: 7,
      action: onStop
    )
    stopButton.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      stopButton.widthAnchor.constraint(equalToConstant: 26),
      stopButton.heightAnchor.constraint(equalToConstant: 24),
    ])

    row.addArrangedSubview(recIcon)
    row.addArrangedSubview(label)
    row.addArrangedSubview(separator)
    row.addArrangedSubview(stopButton)

    glassContainer = FloatingGlassContainerView(
      contentView: row,
      usesExternalSurface: false,
      horizontalPadding: 8,
      verticalPadding: 8,
      isCapsule: true,
      tintColor: NSColor.systemRed.withAlphaComponent(0.08),
      isInteractive: true,
      fallbackStrokeColor: NSColor.labelColor.withAlphaComponent(0.12)
    )
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    glassContainer.translatesAutoresizingMaskIntoConstraints = true
    addSubview(glassContainer)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var wantsDefaultClipping: Bool { false }
  override var fittingSize: NSSize { glassContainer.fittingSize }
  override var intrinsicContentSize: NSSize { glassContainer.fittingSize }

  override func layout() {
    super.layout()
    glassContainer.frame = bounds
  }
}

/// Floating recording status bar with timer, audio indicators, and stop action.
@MainActor
final class RecordingFloatingBarView: NSView {
  private let glassContainer: FloatingGlassContainerView
  private let timerLabel: NSTextField
  private let timerChipWidthConstraint: NSLayoutConstraint

  init(
    elapsedSeconds: Int,
    recordSystemAudio: Bool,
    recordMicrophone: Bool,
    onStop: @escaping () -> Void
  ) {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 5
    row.translatesAutoresizingMaskIntoConstraints = false

    // REC indicator
    let recRow = NSStackView()
    recRow.orientation = .horizontal
    recRow.alignment = .centerY
    recRow.spacing = 5
    recRow.edgeInsets = NSEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
    recRow.translatesAutoresizingMaskIntoConstraints = false
    recRow.toolTip = "Recording"

    let recIcon = AppKitUI.makeSymbolImageView("record.circle.fill", pointSize: 14, weight: .semibold, tintColor: .systemRed)
    let recFont: NSFont = {
      let base = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
      return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 11.5) } ?? base
    }()
    let recLabel = AppKitUI.makeLabel("REC", font: recFont, color: .systemRed)
    recRow.addArrangedSubview(recIcon)
    recRow.addArrangedSubview(recLabel)
    recRow.heightAnchor.constraint(equalToConstant: 28).isActive = true

    // Timer chip
    let timerChip = AppKitCardView(
      cornerRadius: 7,
      borderWidth: 1,
      fillColor: { NSColor.labelColor.withAlphaComponent(0.06) },
      borderColor: { NSColor.labelColor.withAlphaComponent(0.12) }
    )
    timerChip.translatesAutoresizingMaskIntoConstraints = false
    let timeText = Self.formatElapsedTime(elapsedSeconds)
    let label = AppKitUI.makeLabel(
      timeText,
      font: .monospacedSystemFont(ofSize: 12.5, weight: .semibold),
      color: .labelColor,
      alignment: .center
    )
    timerLabel = label
    timerChip.addSubview(label)
    timerChipWidthConstraint = timerChip.widthAnchor.constraint(greaterThanOrEqualToConstant: elapsedSeconds >= 3600 ? 78 : 58)
    NSLayoutConstraint.activate([
      timerChipWidthConstraint,
      timerChip.heightAnchor.constraint(equalToConstant: 28),
      label.leadingAnchor.constraint(equalTo: timerChip.leadingAnchor, constant: 8),
      label.trailingAnchor.constraint(equalTo: timerChip.trailingAnchor, constant: -8),
      label.centerYAnchor.constraint(equalTo: timerChip.centerYAnchor),
    ])

    row.addArrangedSubview(recRow)
    row.addArrangedSubview(timerChip)
    row.addArrangedSubview(ToolbarSeparatorView(color: NSColor.labelColor.withAlphaComponent(0.16), height: 22))
    row.addArrangedSubview(Self.makePassiveIcon(symbol: "display", help: "Screen capture"))
    if recordSystemAudio {
      row.addArrangedSubview(Self.makePassiveIcon(symbol: "speaker.wave.2.fill", help: "System audio enabled"))
    }
    if recordMicrophone {
      row.addArrangedSubview(Self.makePassiveIcon(symbol: "mic.fill", help: "Microphone enabled"))
    }
    row.addArrangedSubview(ToolbarSeparatorView(color: NSColor.labelColor.withAlphaComponent(0.16), height: 22))

    let stopButton = HoverTooltipIconButton(
      symbol: "stop.fill",
      help: "Stop recording",
      isSelected: true,
      symbolFontSize: 14,
      size: CGSize(width: 30, height: 28),
      cornerRadius: 7,
      tintOverride: .systemRed,
      showsInlineTooltip: false,
      action: onStop
    )
    stopButton.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      stopButton.widthAnchor.constraint(equalToConstant: 30),
      stopButton.heightAnchor.constraint(equalToConstant: 28),
    ])
    row.addArrangedSubview(stopButton)

    glassContainer = FloatingGlassContainerView(
      contentView: row,
      usesExternalSurface: false,
      horizontalPadding: 10,
      verticalPadding: 10,
      isCapsule: true,
      tintColor: NSColor.systemRed.withAlphaComponent(0.08),
      isInteractive: true,
      fallbackStrokeColor: NSColor.labelColor.withAlphaComponent(0.12)
    )

    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    glassContainer.translatesAutoresizingMaskIntoConstraints = true
    addSubview(glassContainer)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var wantsDefaultClipping: Bool { false }
  override var fittingSize: NSSize { glassContainer.fittingSize }
  override var intrinsicContentSize: NSSize { glassContainer.fittingSize }

  override func layout() {
    super.layout()
    glassContainer.frame = bounds
  }

  func updateElapsedSeconds(_ seconds: Int) {
    timerLabel.stringValue = Self.formatElapsedTime(seconds)
    timerChipWidthConstraint.constant = seconds >= 3600 ? 78 : 58
    invalidateIntrinsicContentSize()
    needsLayout = true
  }

  private static func makePassiveIcon(symbol: String, help: String) -> NSView {
    let icon = HoverTooltipIconButton(
      symbol: symbol,
      help: help,
      isSelected: true,
      symbolFontSize: 15,
      size: CGSize(width: 30, height: 28),
      cornerRadius: 7,
      showsInlineTooltip: false,
      action: {}
    )
    icon.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: 30),
      icon.heightAnchor.constraint(equalToConstant: 28),
    ])
    return icon
  }

  private static func formatElapsedTime(_ elapsedSeconds: Int) -> String {
    let totalSeconds = max(0, elapsedSeconds)
    let hours = totalSeconds / 3600
    let minutes = (totalSeconds / 60) % 60
    let seconds = totalSeconds % 60
    if hours > 0 {
      return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
    return String(format: "%02d:%02d", minutes, seconds)
  }
}
