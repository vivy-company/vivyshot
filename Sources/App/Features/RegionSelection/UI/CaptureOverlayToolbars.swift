import AppKit
import Combine
import QuartzCore

let toolbarNeutralForeground = NSColor.white.withAlphaComponent(0.9)
let toolbarSecondaryForeground = NSColor.white.withAlphaComponent(0.72)

func captureModeHelpText(_ mode: CaptureMode) -> String {
  switch mode {
  case .screen:
    return "Full screen (⌃Tab modes)"
  case .window:
    return "Selected window (⌃Tab modes)"
  case .selection:
    return "Selected area (⌃Tab modes)"
  }
}

@MainActor
final class CaptureModeSelectionState: ObservableObject {
  @Published private(set) var selectedMode: CaptureMode
  private(set) var lastChangeAnimated = false

  init(selectedMode: CaptureMode = .selection) {
    self.selectedMode = selectedMode
  }

  func setSelectedMode(_ mode: CaptureMode, animated: Bool) {
    guard selectedMode != mode else {
      return
    }
    lastChangeAnimated = animated
    selectedMode = mode
  }
}

/// Horizontal mode selector strip with animated circular selection backdrop.
@MainActor
final class CaptureModeButtonsView: NSView {
  private let modeSelectionState: CaptureModeSelectionState
  private let accentColor: NSColor
  private let isDisabled: Bool
  private let onSelectMode: (CaptureMode) -> Void

  private let selectionCircle = NSView()
  private var modeButtons: [CaptureMode: HoverTooltipCircleModeButton] = [:]
  private var cancellable: AnyCancellable?
  private let itemSize: CGFloat = 34
  private let spacing: CGFloat = 2

  init(
    modeSelectionState: CaptureModeSelectionState,
    accentColor: NSColor,
    isDisabled: Bool = false,
    onSelectMode: @escaping (CaptureMode) -> Void
  ) {
    self.modeSelectionState = modeSelectionState
    self.accentColor = accentColor
    self.isDisabled = isDisabled
    self.onSelectMode = onSelectMode

    let count = CGFloat(CaptureMode.allCases.count)
    let totalWidth = count * itemSize + max(0, count - 1) * spacing
    super.init(frame: CGRect(x: 0, y: 0, width: totalWidth, height: itemSize))
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.masksToBounds = false

    NSLayoutConstraint.activate([
      widthAnchor.constraint(equalToConstant: totalWidth),
      heightAnchor.constraint(equalToConstant: itemSize),
    ])

    selectionCircle.wantsLayer = true
    selectionCircle.layer?.cornerRadius = itemSize * 0.5
    selectionCircle.layer?.borderWidth = 1
    selectionCircle.translatesAutoresizingMaskIntoConstraints = true
    addSubview(selectionCircle)
    applySelectionCircleColors()

    for (index, mode) in CaptureMode.allCases.enumerated() {
      let button = HoverTooltipCircleModeButton(
        symbol: mode.symbolName,
        help: captureModeHelpText(mode),
        isSelected: mode == modeSelectionState.selectedMode,
        isDisabled: isDisabled,
        diameter: 30,
        showsSelectionBackground: false,
        selectedTint: accentColor,
        normalTint: toolbarNeutralForeground
      ) { [weak self] in
        self?.onSelectMode(mode)
      }
      button.translatesAutoresizingMaskIntoConstraints = true
      button.frame = CGRect(x: CGFloat(index) * (itemSize + spacing), y: 0, width: itemSize, height: itemSize)
      addSubview(button)
      modeButtons[mode] = button
    }

    updateSelection(animated: false)

    cancellable = modeSelectionState.$selectedMode
      .dropFirst()
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        guard let self else { return }
        self.updateSelection(animated: self.modeSelectionState.lastChangeAnimated)
      }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var wantsDefaultClipping: Bool { false }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applySelectionCircleColors()
  }

  private func applySelectionCircleColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      if #available(macOS 26.0, *) {
        selectionCircle.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.07).cgColor
        selectionCircle.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.24).cgColor
      } else {
        selectionCircle.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.18).cgColor
        selectionCircle.layer?.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
      }
    }
  }

  private func updateSelection(animated: Bool) {
    let selectedMode = modeSelectionState.selectedMode
    for (mode, button) in modeButtons {
      button.isSelected = (mode == selectedMode)
    }

    let selectedIndex = CaptureMode.allCases.firstIndex(of: selectedMode) ?? 0
    let targetFrame = CGRect(
      x: CGFloat(selectedIndex) * (itemSize + spacing),
      y: 0,
      width: itemSize,
      height: itemSize
    )
    if animated {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.20
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        selectionCircle.animator().frame = targetFrame
      }
    } else {
      selectionCircle.frame = targetFrame
    }
  }
}

/// Reusable AppKit menu button for selecting microphone/webcam source or toggling Off.
@MainActor
final class RecordingSourceMenuButtonView: NSView {
  private let titleText: String
  private let isDisabled: Bool
  private let isLocked: Bool
  private let selectedSourceID: String
  private let sources: [RecordingSourceOption]
  private let isSourceEnabled: Bool
  private let onToggle: () -> Void
  private let onSelectSource: (String) -> Void
  private var menuHandlers: [NSMenuItem: () -> Void] = [:]
  private var mouseDownScreenPoint: NSPoint?

  init(
    title: String,
    labelText: String,
    symbol: String,
    help: String,
    isDisabled: Bool,
    isLocked: Bool,
    accentColor: NSColor,
    selectedSourceID: String,
    sources: [RecordingSourceOption],
    isSourceEnabled: Bool,
    onToggle: @escaping () -> Void,
    onSelectSource: @escaping (String) -> Void
  ) {
    self.titleText = title
    self.isDisabled = isDisabled
    self.isLocked = isLocked
    self.selectedSourceID = selectedSourceID
    self.sources = sources
    self.isSourceEnabled = isSourceEnabled
    self.onToggle = onToggle
    self.onSelectSource = onSelectSource

    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    toolTip = help

    let foreground = isSourceEnabled ? accentColor : toolbarNeutralForeground
    let stack = NSStackView()
    stack.orientation = .horizontal
    stack.alignment = .centerY
    stack.spacing = 4
    stack.translatesAutoresizingMaskIntoConstraints = false

    let iconView = AppKitUI.makeSymbolImageView(symbol, pointSize: 13.5, weight: .semibold, tintColor: foreground)
    let textLabel = AppKitUI.makeLabel(labelText, font: .systemFont(ofSize: 11.5, weight: .semibold), color: foreground)
    let trailingView: NSImageView
    if isLocked {
      trailingView = AppKitUI.makeSymbolImageView(
        "lock.fill",
        pointSize: 9,
        weight: .bold,
        tintColor: NSColor.systemYellow.withAlphaComponent(0.92)
      )
    } else {
      trailingView = AppKitUI.makeSymbolImageView(
        "chevron.down",
        pointSize: 9,
        weight: .bold,
        tintColor: toolbarSecondaryForeground
      )
    }

    stack.addArrangedSubview(iconView)
    stack.addArrangedSubview(textLabel)
    stack.addArrangedSubview(trailingView)
    addSubview(stack)

    NSLayoutConstraint.activate([
      heightAnchor.constraint(equalToConstant: 26),
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
      stack.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])

    alphaValue = (isDisabled || isLocked) ? 0.45 : 1.0
    setAccessibilityElement(true)
    setAccessibilityRole(.popUpButton)
    setAccessibilityLabel(title)
    setAccessibilityEnabled(!(isDisabled || isLocked))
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
    let startPoint = mouseDownScreenPoint
    mouseDownScreenPoint = nil
    super.mouseUp(with: event)
    guard !isDisabled, !isLocked else { return }
    if let startPoint {
      let current = NSEvent.mouseLocation
      let dx = current.x - startPoint.x
      let dy = current.y - startPoint.y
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
    guard !isDisabled, !isLocked else { return false }
    presentMenu()
    return true
  }

  override func accessibilityPerformShowMenu() -> Bool {
    accessibilityPerformPress()
  }

  private func presentMenu() {
    let menu = NSMenu(title: titleText)
    menu.autoenablesItems = false
    menuHandlers.removeAll()

    let selectSource: (String) -> Void = { [isSourceEnabled, onToggle, onSelectSource] sourceID in
      if !isSourceEnabled {
        onToggle()
      }
      onSelectSource(sourceID)
    }

    addMenuItem(to: menu, title: "Off", isSelected: !isSourceEnabled) { [isSourceEnabled, onToggle] in
      if isSourceEnabled {
        onToggle()
      }
    }

    menu.addItem(.separator())

    addMenuItem(
      to: menu,
      title: RecordingSourceOption.systemDefault.name,
      isSelected: isSourceEnabled && selectedSourceID.isEmpty
    ) {
      selectSource(RecordingSourceOption.systemDefault.id)
    }

    if sources.isEmpty {
      let emptyItem = NSMenuItem(title: "No devices found", action: nil, keyEquivalent: "")
      emptyItem.isEnabled = false
      menu.addItem(emptyItem)
    } else {
      for source in sources {
        addMenuItem(
          to: menu,
          title: source.name,
          isSelected: isSourceEnabled && source.id == selectedSourceID
        ) {
          selectSource(source.id)
        }
      }
    }

    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: self)
  }

  private func addMenuItem(to menu: NSMenu, title: String, isSelected: Bool, handler: @escaping () -> Void) {
    let item = NSMenuItem(title: title, action: #selector(menuItemSelected(_:)), keyEquivalent: "")
    item.target = self
    item.state = isSelected ? .on : .off
    menuHandlers[item] = handler
    menu.addItem(item)
  }

  @objc
  private func menuItemSelected(_ sender: NSMenuItem) {
    menuHandlers[sender]?()
  }
}

/// Shared base view providing responder-chain drag-to-reposition for floating capture toolbars.
@MainActor
class DraggableToolbarView: NSView {
  var dragMinimumDistance: CGFloat = 5
  var onDragTranslation: ((CGSize) -> Void)?
  var onDragEnded: (() -> Void)?

  private var dragStartScreenPoint: NSPoint?
  private var dragActivated = false

  override var wantsDefaultClipping: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    dragStartScreenPoint = NSEvent.mouseLocation
    dragActivated = false
  }

  override func mouseDragged(with event: NSEvent) {
    guard let start = dragStartScreenPoint else { return }
    let current = NSEvent.mouseLocation
    let dx = current.x - start.x
    let dy = start.y - current.y // downward positive, matching RegionSelectionView.updateToolbarDrag
    if !dragActivated {
      guard dx * dx + dy * dy >= dragMinimumDistance * dragMinimumDistance else {
        return
      }
      dragActivated = true
    }
    onDragTranslation?(CGSize(width: dx, height: dy))
  }

  override func mouseUp(with event: NSEvent) {
    let wasDragging = dragActivated
    dragStartScreenPoint = nil
    dragActivated = false
    if wasDragging {
      onDragEnded?()
    }
  }
}

extension Array where Element == RecordingTool {
  func shouldSeparateInputSources(after index: Int) -> Bool {
    guard indices.contains(index), self[index].isInputSource else {
      return false
    }

    let nextIndex = index + 1
    return indices.contains(nextIndex) && !self[nextIndex].isInputSource
  }
}
