import AppKit

@MainActor
final class CaptureVideoToolbarView: DraggableToolbarView {
  private let container: FloatingGlassContainerView

  init(
    modeSelectionState: CaptureModeSelectionState,
    usesExternalGlassSurface: Bool = false,
    state: CaptureVideoToolbarState,
    onAction: @escaping (CaptureVideoToolbarAction) -> Void
  ) {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 5
    row.translatesAutoresizingMaskIntoConstraints = false

    func makeIconButton(
      symbol: String,
      help: String,
      isSelected: Bool,
      isDisabled: Bool = false,
      isLocked: Bool = false,
      action: @escaping () -> Void
    ) -> NSView {
      let btn = HoverTooltipIconButton(
        symbol: symbol,
        help: help,
        isSelected: isSelected,
        isDisabled: isDisabled,
        symbolFontSize: 13,
        size: CGSize(width: 26, height: 24),
        cornerRadius: 7,
        tintOverride: isSelected ? state.accentColor : toolbarNeutralForeground,
        isLocked: isLocked,
        action: action
      )
      btn.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        btn.widthAnchor.constraint(equalToConstant: 26),
        btn.heightAnchor.constraint(equalToConstant: 24),
      ])
      return btn
    }

    // Close button
    row.addArrangedSubview(makeIconButton(
      symbol: "xmark.circle.fill",
      help: "Exit capture (Esc)",
      isSelected: false,
      isDisabled: state.isRecordingPending
    ) {
      onAction(.closeCapture)
    })
    row.addArrangedSubview(ToolbarSeparatorView())

    // Capture mode buttons
    let modeButtons = CaptureModeButtonsView(
      modeSelectionState: modeSelectionState,
      accentColor: state.accentColor,
      isDisabled: state.isConfigurationLocked,
      onSelectMode: { mode in
        onAction(.selectCaptureMode(mode))
      }
    )
    row.addArrangedSubview(modeButtons)

    // Configurable tools
    if !state.toolOrder.isEmpty {
      row.addArrangedSubview(ToolbarSeparatorView())
      for (index, tool) in state.toolOrder.enumerated() {
        switch tool {
        case .systemAudio:
          row.addArrangedSubview(makeIconButton(
            symbol: state.recordingControls.recordSystemAudio ? "speaker.wave.2.fill" : "speaker.slash.fill",
            help: "System Audio (⌥⌘A)",
            isSelected: state.recordingControls.recordSystemAudio,
            isDisabled: state.isConfigurationLocked
          ) {
            onAction(.toggleTool(.systemAudio))
          })

        case .microphone:
          let locked = state.lockedTools.contains(.microphone)
          row.addArrangedSubview(RecordingSourceMenuButtonView(
            title: RecordingTool.microphone.title,
            labelText: "Mic",
            symbol: state.recordingControls.recordMicrophone ? "mic.fill" : "mic.slash.fill",
            help: locked ? "Microphone (Paid)" : "Microphone (⌥⌘M)",
            isDisabled: state.isConfigurationLocked,
            isLocked: locked,
            accentColor: state.accentColor,
            selectedSourceID: state.selectedMicrophoneID,
            sources: state.microphoneSources,
            isSourceEnabled: state.recordingControls.recordMicrophone,
            onToggle: { onAction(.toggleTool(.microphone)) },
            onSelectSource: { onAction(.selectMicrophoneSource($0)) }
          ))

        case .webcam:
          let locked = state.lockedTools.contains(.webcam)
          row.addArrangedSubview(RecordingSourceMenuButtonView(
            title: RecordingTool.webcam.title,
            labelText: "Camera",
            symbol: state.recordingControls.showWebcam ? "video.fill" : "video.slash.fill",
            help: locked ? "Webcam Overlay (Paid)" : "Webcam Overlay (⌥⌘W)",
            isDisabled: state.isConfigurationLocked,
            isLocked: locked,
            accentColor: state.accentColor,
            selectedSourceID: state.selectedWebcamID,
            sources: state.webcamSources,
            isSourceEnabled: state.recordingControls.showWebcam,
            onToggle: { onAction(.toggleTool(.webcam)) },
            onSelectSource: { onAction(.selectWebcamSource($0)) }
          ))

        case .mouseClicks:
          row.addArrangedSubview(makeIconButton(
            symbol: state.recordingControls.highlightMouseClicks ? "cursorarrow.rays" : "cursorarrow",
            help: "Mouse Click Highlights (⌥⌘L)",
            isSelected: state.recordingControls.highlightMouseClicks,
            isDisabled: state.isConfigurationLocked
          ) {
            onAction(.toggleTool(.mouseClicks))
          })

        case .keystrokes:
          let locked = state.lockedTools.contains(.keystrokes)
          row.addArrangedSubview(makeIconButton(
            symbol: state.recordingControls.highlightKeystrokes ? "keyboard" : "keyboard.fill",
            help: locked ? "Keystroke Highlights (Paid)" : "Keystroke Highlights (⌥⌘K)",
            isSelected: state.recordingControls.highlightKeystrokes,
            isDisabled: state.isConfigurationLocked,
            isLocked: locked
          ) {
            onAction(.toggleTool(.keystrokes))
          })

        case .countdown:
          row.addArrangedSubview(CountdownMenuButtonView(
            countdown: state.countdown,
            accentColor: state.accentColor,
            isDisabled: state.isConfigurationLocked
          ) { selected in
            onAction(.selectCountdown(selected))
          })
        }

        if state.toolOrder.shouldSeparateInputSources(after: index) {
          row.addArrangedSubview(ToolbarSeparatorView())
        }
      }
    }

    row.addArrangedSubview(ToolbarSeparatorView())

    // Record / Stop button
    let recordWrapper = NSView()
    recordWrapper.translatesAutoresizingMaskIntoConstraints = false
    let recordBtn = CircularToolbarActionButton(
      symbol: state.isRecordingActive ? "stop.circle.fill" : "record.circle.fill",
      pointSize: 13.5,
      accentColor: state.accentColor,
      help: state.isRecordingActive ? "Stop recording (⌥⌘R)" : "Start video recording (Return, ⌥⌘R)",
      isDisabled: state.isRecordingPending
    ) {
      onAction(.toggleRecording)
    }
    recordWrapper.addSubview(recordBtn)
    NSLayoutConstraint.activate([
      recordBtn.leadingAnchor.constraint(equalTo: recordWrapper.leadingAnchor, constant: 4),
      recordBtn.trailingAnchor.constraint(equalTo: recordWrapper.trailingAnchor),
      recordBtn.topAnchor.constraint(equalTo: recordWrapper.topAnchor),
      recordBtn.bottomAnchor.constraint(equalTo: recordWrapper.bottomAnchor),
    ])
    row.addArrangedSubview(recordWrapper)

    container = FloatingGlassContainerView(
      contentView: row,
      usesExternalSurface: usesExternalGlassSurface,
      horizontalPadding: 8,
      verticalPadding: 8,
      isCapsule: true
    )

    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    container.translatesAutoresizingMaskIntoConstraints = true
    addSubview(container)

    onDragTranslation = { translation in
      onAction(.drag(translation))
    }
    onDragEnded = {
      onAction(.dragEnded)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var fittingSize: NSSize { container.fittingSize }
  override var intrinsicContentSize: NSSize { container.fittingSize }

  override func layout() {
    super.layout()
    container.frame = bounds
  }
}

@MainActor
private final class CountdownMenuButtonView: NSView {
  private let countdown: RecordingCountdown
  private let isDisabled: Bool
  private let onSelect: (RecordingCountdown) -> Void
  private var menuHandlers: [NSMenuItem: RecordingCountdown] = [:]
  private var mouseDownScreenPoint: NSPoint?

  init(
    countdown: RecordingCountdown,
    accentColor: NSColor,
    isDisabled: Bool,
    onSelect: @escaping (RecordingCountdown) -> Void
  ) {
    self.countdown = countdown
    self.isDisabled = isDisabled
    self.onSelect = onSelect
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    toolTip = "Countdown: \(countdown.title) (⌥⌘T)"
    alphaValue = isDisabled ? 0.45 : 1.0

    let isEnabled = countdown != .off
    let fg = isEnabled ? accentColor : toolbarNeutralForeground

    let stack = NSStackView(views: [
      AppKitUI.makeSymbolImageView("timer", pointSize: 13.5, weight: .semibold, tintColor: fg),
      AppKitUI.makeLabel(countdown.title, font: .systemFont(ofSize: 11.5, weight: .semibold), color: fg),
      AppKitUI.makeSymbolImageView("chevron.down", pointSize: 9, weight: .bold, tintColor: toolbarSecondaryForeground),
    ])
    stack.orientation = .horizontal
    stack.alignment = .centerY
    stack.spacing = 4
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)

    NSLayoutConstraint.activate([
      heightAnchor.constraint(equalToConstant: 26),
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
      stack.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])

    setAccessibilityElement(true)
    setAccessibilityRole(.popUpButton)
    setAccessibilityLabel("Countdown: \(countdown.title)")
    setAccessibilityEnabled(!isDisabled)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    mouseDownScreenPoint = NSEvent.mouseLocation
    super.mouseDown(with: event)
  }

  override func mouseDragged(with event: NSEvent) {
    super.mouseDragged(with: event)
  }

  override func mouseUp(with event: NSEvent) {
    let start = mouseDownScreenPoint
    mouseDownScreenPoint = nil
    super.mouseUp(with: event)
    guard !isDisabled else { return }
    if let start {
      let current = NSEvent.mouseLocation
      let dx = current.x - start.x
      let dy = current.y - start.y
      if dx * dx + dy * dy >= 25 {
        return
      }
    }
    let local = convert(event.locationInWindow, from: nil)
    if bounds.contains(local) {
      presentMenu()
    }
  }

  override func accessibilityPerformPress() -> Bool {
    guard !isDisabled else { return false }
    presentMenu()
    return true
  }

  override func accessibilityPerformShowMenu() -> Bool {
    accessibilityPerformPress()
  }

  private func presentMenu() {
    let menu = NSMenu()
    menuHandlers.removeAll()
    for option in RecordingCountdown.allCases {
      let item = NSMenuItem(title: option.title, action: #selector(optionSelected(_:)), keyEquivalent: "")
      item.target = self
      item.state = option == countdown ? .on : .off
      menuHandlers[item] = option
      menu.addItem(item)
    }
    menu.popUp(positioning: nil, at: .zero, in: self)
  }

  @objc
  private func optionSelected(_ sender: NSMenuItem) {
    if let option = menuHandlers[sender] {
      onSelect(option)
    }
  }
}
