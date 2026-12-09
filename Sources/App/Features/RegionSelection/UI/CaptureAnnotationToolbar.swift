import AppKit

@MainActor
final class CaptureAnnotationToolbarView: DraggableToolbarView {
  private let container: FloatingGlassContainerView

  init(
    modeSelectionState: CaptureModeSelectionState,
    usesExternalGlassSurface: Bool = false,
    selectedTool: AnnotationTool,
    toolOrder: [AnnotationTool],
    selectedColor: NSColor,
    stitchState: StitchToolbarState?,
    mainAction: ScreenshotMainAction,
    accentColor: NSColor,
    onAction: @escaping (CaptureAnnotationToolbarAction) -> Void
  ) {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 4
    row.translatesAutoresizingMaskIntoConstraints = false

    func makeIconButton(
      symbol: String,
      help: String,
      isSelected: Bool = false,
      isDisabled: Bool = false,
      action: @escaping () -> Void
    ) -> NSView {
      let btn = HoverTooltipIconButton(
        symbol: symbol,
        help: help,
        isSelected: isSelected,
        isDisabled: isDisabled,
        size: CGSize(width: 26, height: 24),
        cornerRadius: 7,
        tintOverride: isSelected ? accentColor : toolbarNeutralForeground,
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
    row.addArrangedSubview(makeIconButton(symbol: "xmark.circle.fill", help: "Exit capture (Esc)") {
      onAction(.closeCapture)
    })
    row.addArrangedSubview(ToolbarSeparatorView())

    // Mode buttons
    let modeButtons = CaptureModeButtonsView(
      modeSelectionState: modeSelectionState,
      accentColor: accentColor,
      onSelectMode: { mode in
        onAction(.selectCaptureMode(mode))
      }
    )
    row.addArrangedSubview(modeButtons)
    row.addArrangedSubview(ToolbarSeparatorView())

    // Color picker well
    let colorWrapper = NSView()
    colorWrapper.translatesAutoresizingMaskIntoConstraints = false
    let colorWell = ElevatedColorWell(frame: NSRect(x: 0, y: 0, width: 28, height: 20))
    colorWell.color = selectedColor.usingColorSpace(.deviceRGB) ?? selectedColor
    colorWell.isBordered = true
    colorWell.wantsLayer = true
    colorWell.layer?.cornerRadius = 5
    colorWell.layer?.masksToBounds = true
    colorWell.toolTip = "Annotation color"
    colorWell.translatesAutoresizingMaskIntoConstraints = false
    colorWell.onColorChange = { newColor in
      onAction(.changeColor(newColor))
    }
    colorWrapper.addSubview(colorWell)
    NSLayoutConstraint.activate([
      colorWell.leadingAnchor.constraint(equalTo: colorWrapper.leadingAnchor, constant: 14),
      colorWell.trailingAnchor.constraint(equalTo: colorWrapper.trailingAnchor, constant: -10),
      colorWell.topAnchor.constraint(equalTo: colorWrapper.topAnchor),
      colorWell.bottomAnchor.constraint(equalTo: colorWrapper.bottomAnchor),
      colorWell.widthAnchor.constraint(equalToConstant: 28),
      colorWell.heightAnchor.constraint(equalToConstant: 20),
    ])
    row.addArrangedSubview(colorWrapper)
    row.addArrangedSubview(ToolbarSeparatorView())

    // Annotation tools
    let toolsStack = NSStackView()
    toolsStack.orientation = .horizontal
    toolsStack.alignment = .centerY
    toolsStack.spacing = 1
    toolsStack.translatesAutoresizingMaskIntoConstraints = false
    for (index, tool) in toolOrder.enumerated() {
      let slot = index + 1
      let help = slot <= 9 ? "\(tool.title) (⌘\(slot))" : tool.title
      toolsStack.addArrangedSubview(makeIconButton(
        symbol: tool.symbolName,
        help: help,
        isSelected: selectedTool == tool
      ) {
        onAction(.selectTool(tool))
      })
    }
    row.addArrangedSubview(toolsStack)
    row.addArrangedSubview(ToolbarSeparatorView())

    // Undo / Redo / Copy / Save
    let editActionsStack = NSStackView()
    editActionsStack.orientation = .horizontal
    editActionsStack.alignment = .centerY
    editActionsStack.spacing = 1
    editActionsStack.translatesAutoresizingMaskIntoConstraints = false
    editActionsStack.addArrangedSubview(makeIconButton(symbol: "arrow.uturn.backward", help: "Undo (⌘Z)") { onAction(.undo) })
    editActionsStack.addArrangedSubview(makeIconButton(symbol: "arrow.uturn.forward", help: "Redo (⇧⌘Z)") { onAction(.redo) })
    editActionsStack.addArrangedSubview(makeIconButton(symbol: "doc.on.doc", help: "Copy (⌘C)") { onAction(.copy) })
    editActionsStack.addArrangedSubview(makeIconButton(symbol: "square.and.arrow.down", help: "Save (⌘S)") { onAction(.save) })
    row.addArrangedSubview(editActionsStack)

    // Optional stitch controls
    if let stitchState {
      row.addArrangedSubview(ToolbarSeparatorView())
      let stitchStack = NSStackView()
      stitchStack.orientation = .horizontal
      stitchStack.alignment = .centerY
      stitchStack.spacing = 1
      stitchStack.translatesAutoresizingMaskIntoConstraints = false
      stitchStack.addArrangedSubview(makeIconButton(
        symbol: stitchState.isRecordingActive ? "stop.circle.fill" : "record.circle",
        help: stitchState.isRecordingActive ? "Stop scrolling capture (⌘N)" : "Start scrolling capture (⌘N)"
      ) {
        onAction(.addStitchSegment)
      })
      if stitchState.canReset {
        stitchStack.addArrangedSubview(makeIconButton(
          symbol: "arrow.counterclockwise",
          help: "Reset stitch (⌘R)",
          isDisabled: stitchState.isCaptureInProgress || stitchState.isRecordingActive
        ) {
          onAction(.resetStitch)
        })
      }
      row.addArrangedSubview(stitchStack)
    }

    row.addArrangedSubview(ToolbarSeparatorView())

    // Main action circular button
    let mainWrapper = NSView()
    mainWrapper.translatesAutoresizingMaskIntoConstraints = false
    let mainBtn = CircularToolbarActionButton(
      symbol: mainAction.symbolName,
      pointSize: 13,
      accentColor: accentColor,
      help: mainAction == .copy ? "Copy (Return, ⌘C)" : "Save (Return, ⌘S)"
    ) {
      onAction(.mainAction)
    }
    mainWrapper.addSubview(mainBtn)
    NSLayoutConstraint.activate([
      mainBtn.leadingAnchor.constraint(equalTo: mainWrapper.leadingAnchor, constant: 6),
      mainBtn.trailingAnchor.constraint(equalTo: mainWrapper.trailingAnchor, constant: -4),
      mainBtn.topAnchor.constraint(equalTo: mainWrapper.topAnchor),
      mainBtn.bottomAnchor.constraint(equalTo: mainWrapper.bottomAnchor),
    ])
    row.addArrangedSubview(mainWrapper)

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
final class CircularToolbarActionButton: NSView {
  private let accentColor: NSColor
  private let isDisabled: Bool
  private let onAction: () -> Void
  private let imageView = NSImageView()
  private var mouseDownScreenPoint: NSPoint?

  init(
    symbol: String,
    pointSize: CGFloat,
    accentColor: NSColor,
    help: String,
    isDisabled: Bool = false,
    action: @escaping () -> Void
  ) {
    self.accentColor = accentColor
    self.isDisabled = isDisabled
    self.onAction = action
    super.init(frame: CGRect(x: 0, y: 0, width: 30, height: 30))
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.cornerRadius = 15
    layer?.borderWidth = 1
    applyBorderColor()
    toolTip = help
    alphaValue = isDisabled ? 0.6 : 1.0

    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
    imageView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)?
      .withSymbolConfiguration(config)
    imageView.contentTintColor = accentColor
    imageView.imageAlignment = .alignCenter
    imageView.imageScaling = .scaleNone
    imageView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(imageView)

    NSLayoutConstraint.activate([
      widthAnchor.constraint(equalToConstant: 30),
      heightAnchor.constraint(equalToConstant: 30),
    ])

    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(help)
    setAccessibilityEnabled(!isDisabled)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyBorderColor()
  }

  private func applyBorderColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.borderColor = accentColor.withAlphaComponent(0.42).cgColor
    }
  }

  override func layout() {
    super.layout()
    imageView.frame = bounds
  }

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
      onAction()
    }
  }

  override func accessibilityPerformPress() -> Bool {
    guard !isDisabled else { return false }
    onAction()
    return true
  }
}
