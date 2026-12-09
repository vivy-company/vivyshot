import AppKit

@MainActor
final class RecordingControlBarView: DraggableToolbarView {
  private let container: FloatingGlassContainerView
  private let startedAt: Date
  private let timerLabel: NSTextField
  private var elapsedTimer: Timer?

  init(
    state: RecordingControlBarState,
    usesExternalGlassSurface: Bool,
    onAction: @escaping (RecordingControlBarAction) -> Void
  ) {
    self.startedAt = state.startedAt

    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 6
    row.translatesAutoresizingMaskIntoConstraints = false

    // Drag handle
    let dragHandle = AppKitUI.makeSymbolImageView(
      "line.3.horizontal",
      pointSize: 12,
      weight: .bold,
      tintColor: toolbarSecondaryForeground
    )
    dragHandle.toolTip = "Drag recording controls"
    NSLayoutConstraint.activate([
      dragHandle.widthAnchor.constraint(equalToConstant: 24),
      dragHandle.heightAnchor.constraint(equalToConstant: 26),
    ])
    row.addArrangedSubview(dragHandle)

    // REC indicator
    let recRow = NSStackView()
    recRow.orientation = .horizontal
    recRow.alignment = .centerY
    recRow.spacing = 5
    recRow.translatesAutoresizingMaskIntoConstraints = false
    let recIcon = AppKitUI.makeSymbolImageView("record.circle.fill", pointSize: 14, weight: .semibold, tintColor: .systemRed)
    let recFont: NSFont = {
      let base = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
      return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 11.5) } ?? base
    }()
    let recLabel = AppKitUI.makeLabel("REC", font: recFont, color: .systemRed)
    recRow.addArrangedSubview(recIcon)
    recRow.addArrangedSubview(recLabel)
    recRow.heightAnchor.constraint(equalToConstant: 26).isActive = true
    row.addArrangedSubview(recRow)

    // Elapsed time label
    let label = AppKitUI.makeLabel(
      Self.formattedElapsedTime(from: state.startedAt, to: Date()),
      font: .monospacedSystemFont(ofSize: 12.5, weight: .semibold),
      color: toolbarNeutralForeground,
      alignment: .center
    )
    timerLabel = label
    NSLayoutConstraint.activate([
      label.widthAnchor.constraint(greaterThanOrEqualToConstant: 58),
      label.heightAnchor.constraint(greaterThanOrEqualToConstant: 26),
    ])
    row.addArrangedSubview(label)

    func helpText(_ text: String, for tool: RecordingTool) -> String {
      state.liveControls.disabledTools.contains(tool) ? "\(text). Change before recording." : text
    }

    func makeToggleButton(
      symbol: String,
      help: String,
      isDisabled: Bool,
      isSelected: Bool,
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
        showsInlineTooltip: false,
        action: action
      )
      btn.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        btn.widthAnchor.constraint(equalToConstant: 26),
        btn.heightAnchor.constraint(equalToConstant: 24),
      ])
      return btn
    }

    // Live toggle tools
    if !state.toolOrder.isEmpty {
      row.addArrangedSubview(ToolbarSeparatorView())
      for (index, tool) in state.toolOrder.enumerated() {
        switch tool {
        case .systemAudio:
          row.addArrangedSubview(makeToggleButton(
            symbol: state.liveControls.recordSystemAudio ? "speaker.wave.2.fill" : "speaker.slash.fill",
            help: helpText(state.liveControls.recordSystemAudio ? "System audio on" : "System audio off", for: .systemAudio),
            isDisabled: state.liveControls.disabledTools.contains(.systemAudio),
            isSelected: state.liveControls.recordSystemAudio
          ) {
            onAction(.toggleTool(.systemAudio))
          })

        case .microphone:
          row.addArrangedSubview(RecordingSourceMenuButtonView(
            title: RecordingTool.microphone.title,
            labelText: "Mic",
            symbol: state.liveControls.recordMicrophone ? "mic.fill" : "mic.slash.fill",
            help: helpText(state.liveControls.recordMicrophone ? "Microphone on" : "Microphone off", for: .microphone),
            isDisabled: state.liveControls.disabledTools.contains(.microphone),
            isLocked: false,
            accentColor: state.accentColor,
            selectedSourceID: state.selectedMicrophoneID,
            sources: state.microphoneSources,
            isSourceEnabled: state.liveControls.recordMicrophone,
            onToggle: { onAction(.toggleTool(.microphone)) },
            onSelectSource: { onAction(.selectMicrophoneSource($0)) }
          ))

        case .webcam:
          row.addArrangedSubview(RecordingSourceMenuButtonView(
            title: RecordingTool.webcam.title,
            labelText: "Camera",
            symbol: state.liveControls.showWebcam ? "video.fill" : "video.slash.fill",
            help: helpText(state.liveControls.showWebcam ? "Camera overlay on" : "Camera overlay off", for: .webcam),
            isDisabled: state.liveControls.disabledTools.contains(.webcam),
            isLocked: false,
            accentColor: state.accentColor,
            selectedSourceID: state.selectedWebcamID,
            sources: state.webcamSources,
            isSourceEnabled: state.liveControls.showWebcam,
            onToggle: { onAction(.toggleTool(.webcam)) },
            onSelectSource: { onAction(.selectWebcamSource($0)) }
          ))

        case .mouseClicks:
          row.addArrangedSubview(makeToggleButton(
            symbol: state.liveControls.highlightMouseClicks ? "cursorarrow.rays" : "cursorarrow",
            help: helpText(state.liveControls.highlightMouseClicks ? "Mouse clicks on" : "Mouse clicks off", for: .mouseClicks),
            isDisabled: state.liveControls.disabledTools.contains(.mouseClicks),
            isSelected: state.liveControls.highlightMouseClicks
          ) {
            onAction(.toggleTool(.mouseClicks))
          })

        case .keystrokes:
          row.addArrangedSubview(makeToggleButton(
            symbol: "keyboard",
            help: helpText(state.liveControls.highlightKeystrokes ? "Keystrokes on" : "Keystrokes off", for: .keystrokes),
            isDisabled: state.liveControls.disabledTools.contains(.keystrokes),
            isSelected: state.liveControls.highlightKeystrokes
          ) {
            onAction(.toggleTool(.keystrokes))
          })

        case .countdown:
          break
        }

        if state.toolOrder.shouldSeparateInputSources(after: index) {
          row.addArrangedSubview(ToolbarSeparatorView())
        }
      }
    }

    row.addArrangedSubview(ToolbarSeparatorView())

    // Stop button
    let stopButton = HoverTooltipIconButton(
      symbol: "stop.fill",
      help: "Stop recording",
      isSelected: true,
      symbolFontSize: 14,
      size: CGSize(width: 30, height: 30),
      cornerRadius: 7,
      tintOverride: .systemRed,
      showsInlineTooltip: false
    ) {
      onAction(.stop)
    }
    stopButton.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      stopButton.widthAnchor.constraint(equalToConstant: 30),
      stopButton.heightAnchor.constraint(equalToConstant: 30),
    ])
    row.addArrangedSubview(stopButton)

    container = FloatingGlassContainerView(
      contentView: row,
      usesExternalSurface: usesExternalGlassSurface,
      horizontalPadding: 8,
      verticalPadding: 8,
      isCapsule: true
    )

    super.init(frame: .zero)
    dragMinimumDistance = 2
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

    let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        self.timerLabel.stringValue = Self.formattedElapsedTime(from: self.startedAt, to: Date())
      }
    }
    RunLoop.main.add(timer, forMode: .common)
    elapsedTimer = timer
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  deinit {
    MainActor.assumeIsolated {
      elapsedTimer?.invalidate()
    }
  }

  override var fittingSize: NSSize { container.fittingSize }
  override var intrinsicContentSize: NSSize { container.fittingSize }

  override func layout() {
    super.layout()
    container.frame = bounds
  }

  private static func formattedElapsedTime(from startedAt: Date, to date: Date) -> String {
    let totalSeconds = max(0, Int(date.timeIntervalSince(startedAt)))
    let hours = totalSeconds / 3600
    let minutes = (totalSeconds / 60) % 60
    let seconds = totalSeconds % 60
    if hours > 0 {
      return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
    return String(format: "%02d:%02d", minutes, seconds)
  }
}
