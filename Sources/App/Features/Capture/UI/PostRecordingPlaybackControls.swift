import AppKit
import Combine

@MainActor
final class PostRecordingPlaybackControlsView: NSView {
  private let reviewState: PostRecordingReviewState
  private let playbackState: PostRecordingPreviewPlaybackState

  private var isScrubbing = false
  private var scrubbedTrimmedSeconds = 0.0
  private var cancellables: Set<AnyCancellable> = []

  private let rootStack = NSStackView()
  private let trimSummaryRow = NSStackView()
  private let trimRangeLabel = NSTextField(labelWithString: "")

  private let playPauseButton = NSButton()
  private let currentTimeLabel = NSTextField(labelWithString: "00:00")
  private let durationLabel = NSTextField(labelWithString: "00:00")
  private let scrubSlider = NSSlider()
  private let trimTimelineView: PostRecordingTrimTimelineView
  private let trimToggleButton = NSButton()
  private var audioToggleButton: NSButton?
  private var minHeightConstraint: NSLayoutConstraint?
  private var topPaddingConstraint: NSLayoutConstraint?
  private var bottomPaddingConstraint: NSLayoutConstraint?

  init(
    reviewState: PostRecordingReviewState,
    playbackState: PostRecordingPreviewPlaybackState
  ) {
    self.reviewState = reviewState
    self.playbackState = playbackState
    self.trimTimelineView = PostRecordingTrimTimelineView(
      reviewState: reviewState,
      playbackState: playbackState
    )
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.backgroundColor = NSColor.black.cgColor

    buildLayout()
    observeState()
    syncUI()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  private var isTrimModeActive: Bool {
    reviewState.editState.isTrimModeActive
  }

  private var selectedDurationSeconds: Double {
    max(0, playbackState.selectedDurationSeconds)
  }

  private var trimmedCurrentSeconds: Double {
    let current = playbackState.currentSeconds - playbackState.trimStartSeconds
    return max(0, min(selectedDurationSeconds, current))
  }

  private var displayedTrimmedSeconds: Double {
    isScrubbing ? scrubbedTrimmedSeconds : trimmedCurrentSeconds
  }

  private func buildLayout() {
    rootStack.orientation = .vertical
    rootStack.alignment = .leading
    rootStack.spacing = 8
    rootStack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(rootStack)

    // Trim summary bar
    trimSummaryRow.orientation = .horizontal
    trimSummaryRow.alignment = .centerY
    trimSummaryRow.spacing = 8
    trimSummaryRow.translatesAutoresizingMaskIntoConstraints = false

    let scissorsIcon = AppKitUI.makeSymbolImageView("scissors", pointSize: 13, weight: .regular, tintColor: .controlAccentColor)
    trimRangeLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
    trimRangeLabel.textColor = NSColor.white.withAlphaComponent(0.75)
    trimRangeLabel.translatesAutoresizingMaskIntoConstraints = false

    let resetTrimButton = ClosureButton(
      title: String(localized: "Reset Trim", bundle: AppLocalizer.shared.bundle),
      bezelStyle: .inline
    ) { [weak self] in
      guard let self else { return }
      self.reviewState.resetTrim()
      self.playbackState.configure(
        durationSeconds: self.reviewState.durationSeconds,
        exportState: self.reviewState.exportState()
      )
      self.playbackState.seek(to: 0)
    }
    resetTrimButton.isBordered = false
    resetTrimButton.font = .systemFont(ofSize: 12, weight: .semibold)
    resetTrimButton.contentTintColor = .controlAccentColor

    let doneButton = ClosureButton(title: String(localized: "Done", bundle: AppLocalizer.shared.bundle)) { [weak self] in
      guard let self else { return }
      self.reviewState.setTrimModeActive(false)
      self.playbackState.seek(to: self.playbackState.trimStartSeconds)
    }
    doneButton.bezelColor = .controlAccentColor
    doneButton.controlSize = .small

    trimSummaryRow.addArrangedSubview(scissorsIcon)
    trimSummaryRow.addArrangedSubview(trimRangeLabel)
    trimSummaryRow.addArrangedSubview(AppKitUI.makeSpacer())
    trimSummaryRow.addArrangedSubview(resetTrimButton)
    trimSummaryRow.addArrangedSubview(doneButton)
    rootStack.addArrangedSubview(trimSummaryRow)
    trimSummaryRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

    // Main transport row
    let transportRow = NSStackView()
    transportRow.orientation = .horizontal
    transportRow.alignment = .centerY
    transportRow.spacing = 12
    transportRow.translatesAutoresizingMaskIntoConstraints = false

    let backButton = makeIconButton(
      symbol: "gobackward.5",
      pointSize: 14,
      help: String(localized: "Back 5 seconds", bundle: AppLocalizer.shared.bundle)
    ) { [weak self] in
      self?.playbackState.skip(by: -5)
    }

    configurePlainButton(playPauseButton, symbol: "play.fill", pointSize: 16, width: 28, height: 28)
    playPauseButton.target = self
    playPauseButton.action = #selector(togglePlaybackPressed)

    let forwardButton = makeIconButton(
      symbol: "goforward.5",
      pointSize: 14,
      help: String(localized: "Forward 5 seconds", bundle: AppLocalizer.shared.bundle)
    ) { [weak self] in
      self?.playbackState.skip(by: 5)
    }

    currentTimeLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
    currentTimeLabel.textColor = NSColor.white.withAlphaComponent(0.78)
    currentTimeLabel.alignment = .right
    currentTimeLabel.translatesAutoresizingMaskIntoConstraints = false
    currentTimeLabel.widthAnchor.constraint(equalToConstant: 46).isActive = true

    scrubSlider.minValue = 0
    scrubSlider.maxValue = 1
    scrubSlider.isContinuous = true
    scrubSlider.target = self
    scrubSlider.action = #selector(scrubSliderChanged(_:))
    scrubSlider.translatesAutoresizingMaskIntoConstraints = false
    scrubSlider.setContentHuggingPriority(.defaultLow, for: .horizontal)

    trimTimelineView.translatesAutoresizingMaskIntoConstraints = false
    trimTimelineView.heightAnchor.constraint(equalToConstant: 42).isActive = true
    trimTimelineView.setContentHuggingPriority(.defaultLow, for: .horizontal)

    durationLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
    durationLabel.textColor = NSColor.white.withAlphaComponent(0.55)
    durationLabel.alignment = .left
    durationLabel.translatesAutoresizingMaskIntoConstraints = false
    durationLabel.widthAnchor.constraint(equalToConstant: 46).isActive = true

    configurePlainButton(trimToggleButton, symbol: "scissors", pointSize: 14, width: 24, height: 24)
    trimToggleButton.toolTip = String(localized: "Trim", bundle: AppLocalizer.shared.bundle)
    trimToggleButton.target = self
    trimToggleButton.action = #selector(toggleTrimPressed)

    transportRow.addArrangedSubview(backButton)
    transportRow.addArrangedSubview(playPauseButton)
    transportRow.addArrangedSubview(forwardButton)
    transportRow.addArrangedSubview(currentTimeLabel)
    transportRow.addArrangedSubview(scrubSlider)
    transportRow.addArrangedSubview(trimTimelineView)
    transportRow.addArrangedSubview(durationLabel)
    transportRow.addArrangedSubview(trimToggleButton)

    if reviewState.hasAudio {
      let audioButton = NSButton()
      configurePlainButton(audioButton, symbol: "speaker.wave.2", pointSize: 14, width: 24, height: 24)
      audioButton.target = self
      audioButton.action = #selector(toggleAudioPressed)
      transportRow.addArrangedSubview(audioButton)
      audioToggleButton = audioButton
    }

    rootStack.addArrangedSubview(transportRow)
    transportRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

    let minHeight = heightAnchor.constraint(greaterThanOrEqualToConstant: 52)
    let topPad = rootStack.topAnchor.constraint(equalTo: topAnchor, constant: 10)
    let bottomPad = rootStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
    minHeightConstraint = minHeight
    topPaddingConstraint = topPad
    bottomPaddingConstraint = bottomPad

    NSLayoutConstraint.activate([
      minHeight,
      rootStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
      rootStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
      topPad,
      bottomPad,
    ])
  }

  private func observeState() {
    reviewState.$editState
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.syncUI()
      }
      .store(in: &cancellables)

    playbackState.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.syncUI()
      }
      .store(in: &cancellables)
  }

  private func syncUI() {
    let trimActive = isTrimModeActive
    trimSummaryRow.isHidden = !trimActive
    scrubSlider.isHidden = trimActive
    trimTimelineView.isHidden = !trimActive
    rootStack.spacing = trimActive ? 8 : 0
    minHeightConstraint?.constant = trimActive ? 88 : 52
    topPaddingConstraint?.constant = trimActive ? 12 : 10
    bottomPaddingConstraint?.constant = trimActive ? -12 : -10

    let state = reviewState.exportState()
    trimRangeLabel.stringValue = "\(Self.formatTime(Double(state.trimStartMS) / 1000.0)) - \(Self.formatTime(Double(state.trimEndMS) / 1000.0)) · \(Self.formatTime(state.trimmedDurationSeconds))"

    let playSymbol = playbackState.isPlaying ? "pause.fill" : "play.fill"
    let playConfig = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
    playPauseButton.image = NSImage(systemSymbolName: playSymbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(playConfig)
    playPauseButton.toolTip = playbackState.isPlaying
      ? String(localized: "Pause", bundle: AppLocalizer.shared.bundle)
      : String(localized: "Play", bundle: AppLocalizer.shared.bundle)

    currentTimeLabel.stringValue = Self.formatTime(trimActive ? playbackState.currentSeconds : displayedTrimmedSeconds)
    durationLabel.stringValue = Self.formatTime(trimActive ? playbackState.selectedDurationSeconds : selectedDurationSeconds)

    scrubSlider.maxValue = max(0.1, selectedDurationSeconds)
    scrubSlider.isEnabled = playbackState.durationSeconds > 0 && selectedDurationSeconds > 0
    if !isScrubbing {
      scrubSlider.doubleValue = min(scrubSlider.maxValue, max(0, trimmedCurrentSeconds))
    }

    trimTimelineView.isEnabled = playbackState.durationSeconds > 0
    trimTimelineView.needsDisplay = true

    trimToggleButton.contentTintColor = trimActive ? .controlAccentColor : NSColor.white.withAlphaComponent(0.86)

    if let audioToggleButton {
      let enabled = reviewState.editState.isOutputAudioEnabled
      let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
      audioToggleButton.image = NSImage(systemSymbolName: enabled ? "speaker.wave.2" : "speaker.slash", accessibilityDescription: nil)?
        .withSymbolConfiguration(config)
      audioToggleButton.toolTip = enabled
        ? String(localized: "Mute final output", bundle: AppLocalizer.shared.bundle)
        : String(localized: "Include sound in final output", bundle: AppLocalizer.shared.bundle)
    }
  }

  @objc
  private func togglePlaybackPressed() {
    playbackState.togglePlayback()
  }

  @objc
  private func toggleTrimPressed() {
    reviewState.setTrimModeActive(!isTrimModeActive)
  }

  @objc
  private func toggleAudioPressed() {
    reviewState.toggleOutputAudio()
  }

  @objc
  private func scrubSliderChanged(_ sender: NSSlider) {
    let eventType = NSApp.currentEvent?.type
    scrubbedTrimmedSeconds = sender.doubleValue
    switch eventType {
    case .leftMouseDown:
      isScrubbing = true
      currentTimeLabel.stringValue = Self.formatTime(scrubbedTrimmedSeconds)
    case .leftMouseDragged:
      isScrubbing = true
      currentTimeLabel.stringValue = Self.formatTime(scrubbedTrimmedSeconds)
    case .leftMouseUp:
      isScrubbing = false
      seekWithinTrimmedClip(to: scrubbedTrimmedSeconds)
    default:
      isScrubbing = false
      seekWithinTrimmedClip(to: scrubbedTrimmedSeconds)
    }
  }

  private func seekWithinTrimmedClip(to seconds: Double) {
    let clamped = max(0, min(selectedDurationSeconds, seconds))
    playbackState.seek(to: playbackState.trimStartSeconds + clamped)
  }

  private func makeIconButton(symbol: String, pointSize: CGFloat, help: String, action: @escaping () -> Void) -> NSButton {
    let button = ClosureButton(onAction: action)
    configurePlainButton(button, symbol: symbol, pointSize: pointSize, width: 24, height: 24)
    button.toolTip = help
    return button
  }

  private func configurePlainButton(_ button: NSButton, symbol: String, pointSize: CGFloat, width: CGFloat, height: CGFloat) {
    button.isBordered = false
    button.bezelStyle = .inline
    button.imagePosition = .imageOnly
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
    button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(config)
    button.contentTintColor = NSColor.white.withAlphaComponent(0.86)
    button.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      button.widthAnchor.constraint(equalToConstant: width),
      button.heightAnchor.constraint(equalToConstant: height),
    ])
  }

  static func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else {
      return "00:00"
    }
    let total = Int(seconds.rounded(.down))
    return String(format: "%02d:%02d", total / 60, total % 60)
  }
}

private enum PostRecordingTimelineDragTarget {
  case start
  case end
  case playhead
}

@MainActor
private final class PostRecordingTrimTimelineView: NSView {
  private let reviewState: PostRecordingReviewState
  private let playbackState: PostRecordingPreviewPlaybackState
  private var dragTarget: PostRecordingTimelineDragTarget?
  var isEnabled = true

  init(
    reviewState: PostRecordingReviewState,
    playbackState: PostRecordingPreviewPlaybackState
  ) {
    self.reviewState = reviewState
    self.playbackState = playbackState
    super.init(frame: .zero)
    wantsLayer = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    let width = max(1, bounds.width)
    let height = bounds.height
    let startX = xPosition(forMS: reviewState.editState.trimStartMS, width: width)
    let endX = xPosition(forMS: reviewState.editState.trimEndMS, width: width)
    let playheadX = xPosition(forSeconds: playbackState.currentSeconds, width: width)

    let trackHeight: CGFloat = 26
    let trackY = (height - trackHeight) * 0.5
    let trackRect = CGRect(x: 0, y: trackY, width: width, height: trackHeight)
    let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: 5, yRadius: 5)
    NSColor.white.withAlphaComponent(0.16).setFill()
    trackPath.fill()

    // Dimmed regions outside trim range
    NSColor.black.withAlphaComponent(0.48).setFill()
    if startX > 0 {
      NSBezierPath(roundedRect: CGRect(x: 0, y: trackY, width: startX, height: trackHeight), xRadius: 5, yRadius: 5).fill()
    }
    if width - endX > 0 {
      NSBezierPath(roundedRect: CGRect(x: endX, y: trackY, width: width - endX, height: trackHeight), xRadius: 5, yRadius: 5).fill()
    }

    // Selected trim range box
    let selHeight: CGFloat = 30
    let selY = (height - selHeight) * 0.5
    let selRect = CGRect(x: startX, y: selY, width: max(2, endX - startX), height: selHeight)
    let selPath = NSBezierPath(roundedRect: selRect, xRadius: 6, yRadius: 6)
    NSColor.controlAccentColor.withAlphaComponent(0.24).setFill()
    selPath.fill()
    NSColor.controlAccentColor.withAlphaComponent(0.9).setStroke()
    selPath.lineWidth = 1.5
    selPath.stroke()

    // Trim handles
    drawTrimHandle(atX: max(0, startX - 6), height: height)
    drawTrimHandle(atX: min(width - 12, endX - 6), height: height)

    // Playhead
    let playheadHeight: CGFloat = 36
    let playheadRect = CGRect(
      x: min(width - 2, max(0, playheadX - 1)),
      y: (height - playheadHeight) * 0.5,
      width: 2,
      height: playheadHeight
    )
    NSColor.white.setFill()
    NSBezierPath(rect: playheadRect).fill()
  }

  private func drawTrimHandle(atX x: CGFloat, height: CGFloat) {
    let handleHeight: CGFloat = 34
    let handleRect = CGRect(x: x, y: (height - handleHeight) * 0.5, width: 12, height: handleHeight)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: handleRect, xRadius: 3, yRadius: 3).fill()

    let gripRect = CGRect(x: x + 5, y: (height - 16) * 0.5, width: 2, height: 16)
    NSColor.black.withAlphaComponent(0.34).setFill()
    NSBezierPath(roundedRect: gripRect, xRadius: 1, yRadius: 1).fill()
  }

  override func mouseDown(with event: NSEvent) {
    guard isEnabled else { return }
    let local = convert(event.locationInWindow, from: nil)
    handlePointer(atX: local.x, isInitial: true)
  }

  override func mouseDragged(with event: NSEvent) {
    guard isEnabled else { return }
    let local = convert(event.locationInWindow, from: nil)
    handlePointer(atX: local.x, isInitial: false)
  }

  override func mouseUp(with event: NSEvent) {
    dragTarget = nil
  }

  private func handlePointer(atX rawX: CGFloat, isInitial: Bool) {
    let width = max(1, bounds.width)
    let locationX = min(max(0, rawX), width)
    let startX = xPosition(forMS: reviewState.editState.trimStartMS, width: width)
    let endX = xPosition(forMS: reviewState.editState.trimEndMS, width: width)

    let target: PostRecordingTimelineDragTarget
    if isInitial || dragTarget == nil {
      if abs(locationX - startX) <= 24 {
        target = .start
      } else if abs(locationX - endX) <= 24 {
        target = .end
      } else {
        target = .playhead
      }
      dragTarget = target
    } else {
      target = dragTarget!
    }

    let targetMS = UInt32((Double(locationX / width) * Double(reviewState.durationMS)).rounded())
    switch target {
    case .start:
      reviewState.updateTrim(
        startMS: targetMS,
        endMS: reviewState.editState.trimEndMS,
        activeHandle: .start
      )
      playbackState.configure(durationSeconds: reviewState.durationSeconds, exportState: reviewState.exportState())
      playbackState.seek(to: Double(reviewState.editState.trimStartMS) / 1000.0)
    case .end:
      reviewState.updateTrim(
        startMS: reviewState.editState.trimStartMS,
        endMS: targetMS,
        activeHandle: .end
      )
      playbackState.configure(durationSeconds: reviewState.durationSeconds, exportState: reviewState.exportState())
    case .playhead:
      playbackState.seek(to: Double(targetMS) / 1000.0)
    }
    needsDisplay = true
  }

  private func xPosition(forMS milliseconds: UInt32, width: CGFloat) -> CGFloat {
    let progress = Double(milliseconds) / Double(max(1, reviewState.durationMS))
    return min(width, max(0, width * CGFloat(progress)))
  }

  private func xPosition(forSeconds seconds: Double, width: CGFloat) -> CGFloat {
    guard reviewState.durationSeconds > 0 else {
      return 0
    }
    let progress = seconds / reviewState.durationSeconds
    return min(width, max(0, width * CGFloat(progress)))
  }
}
