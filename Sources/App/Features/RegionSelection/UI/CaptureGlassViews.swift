import AppKit
import QuartzCore

/// Non-interactive capture hint shown near the selection overlay.
@MainActor
final class CaptureHintGlassCardView: NSView {
  private let container: FloatingGlassContainerView
  private let primaryLabel: NSTextField
  private let secondaryLabel: NSTextField

  init(selectedType: CaptureContentType, usesExternalGlassSurface: Bool = false) {
    primaryLabel = AppKitUI.makeLabel(
      Self.primaryHintText(for: selectedType),
      font: .systemFont(ofSize: 12.5, weight: .semibold),
      color: .labelColor
    )
    secondaryLabel = AppKitUI.makeLabel(
      "Esc cancel  •  1 screenshot  •  2 video  •  ⇧Tab switch",
      font: .systemFont(ofSize: 11, weight: .medium),
      color: .secondaryLabelColor
    )

    let stack = NSStackView(views: [primaryLabel, secondaryLabel])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 4
    stack.translatesAutoresizingMaskIntoConstraints = false

    container = FloatingGlassContainerView(
      contentView: stack,
      usesExternalSurface: usesExternalGlassSurface,
      horizontalPadding: 12,
      verticalPadding: 9,
      isCapsule: false,
      cornerRadius: 12,
      tintColor: NSColor.white.withAlphaComponent(0.08),
      isInteractive: false,
      fallbackStrokeColor: NSColor.labelColor.withAlphaComponent(0.12)
    )

    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.26
    layer?.shadowRadius = 12
    layer?.shadowOffset = CGSize(width: 0, height: -5)

    container.translatesAutoresizingMaskIntoConstraints = true
    addSubview(container)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override var fittingSize: NSSize { container.fittingSize }
  override var intrinsicContentSize: NSSize { container.fittingSize }

  override func layout() {
    super.layout()
    container.frame = bounds
  }

  func update(selectedType: CaptureContentType) {
    primaryLabel.stringValue = Self.primaryHintText(for: selectedType)
    invalidateIntrinsicContentSize()
    needsLayout = true
  }

  private static func primaryHintText(for selectedType: CaptureContentType) -> String {
    if selectedType == .screenshot {
      return String(localized: "Click a window or drag an area", bundle: AppLocalizer.shared.bundle)
    }
    return String(localized: "Click a window or drag an area for video", bundle: AppLocalizer.shared.bundle)
  }
}

@MainActor
final class CaptureTypeSidebarView: NSView {
  private var selectedType: CaptureContentType
  private let onSelectType: (CaptureContentType) -> Void
  private let container: FloatingGlassContainerView
  private let panelView: FixedSizeSidebarPanelView
  private let selectionRail = NSView()
  private var typeButtons: [CaptureContentType: CaptureTypeSidebarButton] = [:]

  init(
    selectedType: CaptureContentType,
    usesExternalGlassSurface: Bool = false,
    onSelectType: @escaping (CaptureContentType) -> Void
  ) {
    self.selectedType = selectedType
    self.onSelectType = onSelectType

    let count = CGFloat(CaptureContentType.allCases.count)
    let railHeight = max(44, count * 44 + max(0, count - 1) * 4)
    panelView = FixedSizeSidebarPanelView(fixedSize: NSSize(width: 44, height: railHeight))

    container = FloatingGlassContainerView(
      contentView: panelView,
      usesExternalSurface: usesExternalGlassSurface,
      horizontalPadding: 6,
      verticalPadding: 6,
      isCapsule: true,
      fallbackStrokeColor: NSColor.white.withAlphaComponent(0.1)
    )

    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.24
    layer?.shadowRadius = 12
    layer?.shadowOffset = CGSize(width: 0, height: -6)

    selectionRail.wantsLayer = true
    selectionRail.layer?.cornerRadius = 17
    selectionRail.layer?.cornerCurve = .continuous
    selectionRail.layer?.borderWidth = 1
    selectionRail.translatesAutoresizingMaskIntoConstraints = true
    panelView.addSubview(selectionRail)
    applySelectionRailColors()

    for (index, type) in CaptureContentType.allCases.enumerated() {
      let button = CaptureTypeSidebarButton(
        type: type,
        isSelected: type == selectedType,
        help: Self.captureTypeHelp(type)
      ) { [weak self] in
        self?.onSelectType(type)
      }
      button.translatesAutoresizingMaskIntoConstraints = true
      let y = Self.buttonY(forIndex: index, totalCount: CaptureContentType.allCases.count)
      button.frame = CGRect(x: 0, y: y, width: 44, height: 44)
      panelView.addSubview(button)
      typeButtons[type] = button
    }

    container.translatesAutoresizingMaskIntoConstraints = true
    addSubview(container)
    updateSelectionRail(animated: false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var wantsDefaultClipping: Bool { false }
  override var fittingSize: NSSize { container.fittingSize }
  override var intrinsicContentSize: NSSize { container.fittingSize }

  override func layout() {
    super.layout()
    container.frame = bounds
    updateSelectionRail(animated: false)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applySelectionRailColors()
  }

  private func applySelectionRailColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      selectionRail.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.07).cgColor
      selectionRail.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.24).cgColor
    }
  }

  func update(selectedType: CaptureContentType, animated: Bool = true) {
    guard self.selectedType != selectedType else { return }
    self.selectedType = selectedType
    for (type, button) in typeButtons {
      button.isSelected = (type == selectedType)
    }
    updateSelectionRail(animated: animated)
  }

  private func updateSelectionRail(animated: Bool) {
    let allCases = CaptureContentType.allCases
    let selectedIndex = allCases.firstIndex(of: selectedType) ?? 0
    let y = Self.buttonY(forIndex: selectedIndex, totalCount: allCases.count) + 4
    let targetFrame = CGRect(x: 4, y: y, width: 36, height: 36)
    if animated {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.20
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        selectionRail.animator().frame = targetFrame
      }
    } else {
      selectionRail.frame = targetFrame
    }
  }

  private static func buttonY(forIndex index: Int, totalCount: Int) -> CGFloat {
    // Top-to-bottom ordering in non-flipped Cocoa coordinates
    let fromBottom = (totalCount - 1) - index
    return CGFloat(fromBottom) * 48
  }

  private static func captureTypeHelp(_ type: CaptureContentType) -> String {
    switch type {
    case .screenshot:
      return "Screenshot (1, ⇧Tab)"
    case .video:
      return "Video (2, ⇧Tab)"
    }
  }
}

@MainActor
private final class CaptureTypeSidebarButton: NSView {
  let type: CaptureContentType
  var isSelected: Bool {
    didSet { updateAppearance() }
  }
  private let onAction: () -> Void
  private let iconView = NSImageView()
  private let dotView = NSView()

  init(type: CaptureContentType, isSelected: Bool, help: String, action: @escaping () -> Void) {
    self.type = type
    self.isSelected = isSelected
    self.onAction = action
    super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
    wantsLayer = true
    toolTip = help

    iconView.imageAlignment = .alignCenter
    iconView.imageScaling = .scaleNone
    iconView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(iconView)

    dotView.wantsLayer = true
    dotView.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
    dotView.layer?.cornerRadius = 2.5
    dotView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(dotView)

    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(help)
    updateAppearance()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func layout() {
    super.layout()
    iconView.frame = bounds
    dotView.frame = CGRect(x: bounds.width - 12, y: 7, width: 5, height: 5)
  }

  override func mouseUp(with event: NSEvent) {
    let local = convert(event.locationInWindow, from: nil)
    if bounds.contains(local) {
      onAction()
    }
  }

  override func accessibilityPerformPress() -> Bool {
    onAction()
    return true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyDotColor()
  }

  private func applyDotColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      dotView.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
    }
  }

  private func updateAppearance() {
    let config = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
    iconView.image = NSImage(systemSymbolName: type.symbolName, accessibilityDescription: toolTip)?
      .withSymbolConfiguration(config)
    iconView.contentTintColor = isSelected ? .controlAccentColor : NSColor.labelColor.withAlphaComponent(0.82)
    dotView.isHidden = !isSelected
    applyDotColor()
  }
}

private final class FixedSizeSidebarPanelView: NSView {
  private let fixedSize: NSSize

  init(fixedSize: NSSize) {
    self.fixedSize = fixedSize
    super.init(frame: CGRect(origin: .zero, size: fixedSize))
    translatesAutoresizingMaskIntoConstraints = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var intrinsicContentSize: NSSize { fixedSize }
  override var fittingSize: NSSize { fixedSize }
}
