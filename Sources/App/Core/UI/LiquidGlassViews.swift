import AppKit
import QuartzCore

// MARK: - Flipped Containers

final class FlippedView: NSView {
  override var isFlipped: Bool { true }
}

final class FlippedClipView: NSClipView {
  override var isFlipped: Bool { true }
}

// MARK: - Floating Glass Surface

/// Reusable AppKit glass/material container supporting macOS 26+ Liquid Glass
/// and macOS 15+ visual effect fallback while allowing hover tooltips to overflow.
@MainActor
final class FloatingGlassContainerView: NSView {
  let contentView: NSView
  var horizontalPadding: CGFloat
  var verticalPadding: CGFloat
  var isCapsule: Bool
  var cornerRadius: CGFloat
  var usesExternalSurface: Bool

  private let shellView: NSView?
  private let fallbackBorderLayer: CAShapeLayer?
  private let tintColor: NSColor?
  private let fallbackStrokeColor: NSColor?

  init(
    contentView: NSView,
    usesExternalSurface: Bool = false,
    horizontalPadding: CGFloat = 8,
    verticalPadding: CGFloat = 8,
    isCapsule: Bool = true,
    cornerRadius: CGFloat = 12,
    tintColor: NSColor? = nil,
    isInteractive: Bool = true,
    fallbackStrokeColor: NSColor? = nil
  ) {
    self.contentView = contentView
    self.horizontalPadding = horizontalPadding
    self.verticalPadding = verticalPadding
    self.isCapsule = isCapsule
    self.cornerRadius = cornerRadius
    self.usesExternalSurface = usesExternalSurface
    self.tintColor = tintColor
    self.fallbackStrokeColor = fallbackStrokeColor

    if usesExternalSurface {
      shellView = nil
      fallbackBorderLayer = nil
    } else if #available(macOS 26.0, *) {
      let glassView = NSGlassEffectView()
      glassView.style = .regular
      glassView.tintColor = tintColor
      if #available(macOS 27.0, *) {
        glassView.effectIsInteractive = isInteractive
      }
      shellView = glassView
      fallbackBorderLayer = nil
    } else {
      let visualEffect = NSVisualEffectView()
      visualEffect.blendingMode = .behindWindow
      visualEffect.material = .hudWindow
      visualEffect.state = .active
      visualEffect.wantsLayer = true
      visualEffect.layer?.masksToBounds = true
      if let tintColor {
        visualEffect.layer?.backgroundColor = tintColor.cgColor
      }
      shellView = visualEffect
      if let fallbackStrokeColor {
        let border = CAShapeLayer()
        border.fillColor = nil
        border.strokeColor = fallbackStrokeColor.cgColor
        border.lineWidth = 1
        fallbackBorderLayer = border
      } else {
        fallbackBorderLayer = nil
      }
    }

    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor.clear.cgColor
    layer?.isOpaque = false
    layer?.masksToBounds = false

    if let shellView {
      shellView.translatesAutoresizingMaskIntoConstraints = true
      addSubview(shellView)
      if let fallbackBorderLayer {
        shellView.layer?.addSublayer(fallbackBorderLayer)
      }
    }

    contentView.translatesAutoresizingMaskIntoConstraints = true
    contentView.wantsLayer = true
    contentView.layer?.backgroundColor = NSColor.clear.cgColor
    contentView.layer?.masksToBounds = false
    let initialContentSize = contentView.fittingSize
    if initialContentSize.width > 0, initialContentSize.height > 0 {
      contentView.frame = CGRect(origin: .zero, size: initialContentSize)
    }
    addSubview(contentView)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var isOpaque: Bool { false }
  override var wantsDefaultClipping: Bool { false }

  override var fittingSize: NSSize {
    contentView.layoutSubtreeIfNeeded()
    let inner = contentView.fittingSize
    return NSSize(
      width: ceil(inner.width + horizontalPadding * 2),
      height: ceil(inner.height + verticalPadding * 2)
    )
  }

  override var intrinsicContentSize: NSSize {
    fittingSize
  }

  override func layout() {
    super.layout()
    let resolvedRadius = isCapsule ? bounds.height * 0.5 : cornerRadius
    if let shellView {
      shellView.frame = bounds
      if #available(macOS 26.0, *), let glassView = shellView as? NSGlassEffectView {
        glassView.cornerRadius = resolvedRadius
      } else {
        shellView.layer?.cornerRadius = resolvedRadius
        if let fallbackBorderLayer {
          fallbackBorderLayer.frame = shellView.bounds
          let insetRect = shellView.bounds.insetBy(dx: 0.5, dy: 0.5)
          fallbackBorderLayer.path = CGPath(
            roundedRect: insetRect,
            cornerWidth: resolvedRadius,
            cornerHeight: resolvedRadius,
            transform: nil
          )
        }
      }
    }

    let insetBounds = bounds.insetBy(dx: horizontalPadding, dy: verticalPadding)
    if insetBounds.width > 0, insetBounds.height > 0 {
      contentView.frame = insetBounds
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyFallbackColors()
  }

  private func applyFallbackColors() {
    guard let shellView else { return }
    if #available(macOS 26.0, *), shellView is NSGlassEffectView {
      return
    }
    effectiveAppearance.performAsCurrentDrawingAppearance {
      if let tintColor {
        shellView.layer?.backgroundColor = tintColor.cgColor
      }
      if let fallbackStrokeColor {
        fallbackBorderLayer?.strokeColor = fallbackStrokeColor.cgColor
      }
    }
  }
}

// MARK: - Hover Tooltip Bubble

@MainActor
final class HoverTooltipBubbleView: NSView {
  private let label = NSTextField(labelWithString: "")

  init(text: String) {
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
    layer?.cornerRadius = 8
    layer?.cornerCurve = .continuous
    layer?.borderWidth = 1
    layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.26
    layer?.shadowRadius = 8
    layer?.shadowOffset = CGSize(width: 0, height: -3)
    layer?.masksToBounds = false

    label.stringValue = text
    label.font = .systemFont(ofSize: 12, weight: .medium)
    label.textColor = .white
    label.maximumNumberOfLines = 1
    label.lineBreakMode = .byTruncatingTail
    label.translatesAutoresizingMaskIntoConstraints = false
    addSubview(label)

    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
      label.topAnchor.constraint(equalTo: topAnchor, constant: 6),
      label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  var text: String {
    get { label.stringValue }
    set {
      label.stringValue = newValue
      invalidateIntrinsicContentSize()
      needsLayout = true
    }
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }
}

// MARK: - Hover Tooltip Buttons

@MainActor
final class HoverTooltipCircleModeButton: NSView {
  var symbol: String {
    didSet { updateAppearance() }
  }
  var helpText: String {
    didSet {
      toolTip = helpText
      tooltipView?.text = helpText
    }
  }
  var isSelected: Bool {
    didSet { updateAppearance() }
  }
  var isDisabled: Bool {
    didSet { updateAppearance() }
  }
  let diameter: CGFloat
  var showsSelectionBackground: Bool {
    didSet { updateAppearance() }
  }
  var selectedTint: NSColor {
    didSet { updateAppearance() }
  }
  var normalTint: NSColor {
    didSet { updateAppearance() }
  }
  var onAction: () -> Void

  private let imageView = NSImageView()
  private let selectionBackgroundView = NSView()
  private var trackingArea: NSTrackingArea?
  private var tooltipView: HoverTooltipBubbleView?
  private var isHovered = false
  private var mouseDownScreenPoint: NSPoint?

  init(
    symbol: String,
    help: String,
    isSelected: Bool,
    isDisabled: Bool = false,
    diameter: CGFloat = 30,
    showsSelectionBackground: Bool = true,
    selectedTint: NSColor = .controlAccentColor,
    normalTint: NSColor = NSColor.white.withAlphaComponent(0.9),
    action: @escaping () -> Void
  ) {
    self.symbol = symbol
    self.helpText = help
    self.isSelected = isSelected
    self.isDisabled = isDisabled
    self.diameter = diameter
    self.showsSelectionBackground = showsSelectionBackground
    self.selectedTint = selectedTint
    self.normalTint = normalTint
    self.onAction = action

    let side = diameter + 4
    super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
    wantsLayer = true
    layer?.masksToBounds = false
    toolTip = help

    selectionBackgroundView.wantsLayer = true
    selectionBackgroundView.layer?.cornerRadius = side * 0.5
    selectionBackgroundView.layer?.borderWidth = 1
    selectionBackgroundView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(selectionBackgroundView)

    imageView.imageAlignment = .alignCenter
    imageView.imageScaling = .scaleNone
    imageView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(imageView)

    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(help)

    updateAppearance()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var wantsDefaultClipping: Bool { false }

  override var intrinsicContentSize: NSSize {
    let side = diameter + 4
    return NSSize(width: side, height: side)
  }

  override var fittingSize: NSSize {
    intrinsicContentSize
  }

  override func layout() {
    super.layout()
    selectionBackgroundView.frame = bounds
    selectionBackgroundView.layer?.cornerRadius = bounds.height * 0.5
    imageView.frame = bounds
    layoutTooltipIfVisible()
  }

  override func updateTrackingAreas() {
    if let trackingArea {
      removeTrackingArea(trackingArea)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    trackingArea = area
    super.updateTrackingAreas()
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }

  override func mouseEntered(with event: NSEvent) {
    super.mouseEntered(with: event)
    isHovered = true
    showTooltip()
  }

  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    isHovered = false
    hideTooltip()
  }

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
    guard !isDisabled else { return }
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
      triggerAction()
    }
  }

  override func accessibilityPerformPress() -> Bool {
    guard !isDisabled else { return false }
    triggerAction()
    return true
  }

  private func triggerAction() {
    if #available(macOS 14.0, *) {
      imageView.addSymbolEffect(.bounce)
    }
    onAction()
  }

  private func updateAppearance() {
    let config = NSImage.SymbolConfiguration(pointSize: max(12, diameter * 0.46), weight: .semibold)
    imageView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: helpText)?
      .withSymbolConfiguration(config)
    imageView.contentTintColor = isSelected ? selectedTint : normalTint

    selectionBackgroundView.isHidden = !(showsSelectionBackground && isSelected)
    if showsSelectionBackground && isSelected {
      selectionBackgroundView.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.18).cgColor
      selectionBackgroundView.layer?.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
    }

    alphaValue = isDisabled ? 0.45 : 1.0
    setAccessibilityLabel(helpText)
    setAccessibilityEnabled(!isDisabled)
  }

  private func showTooltip() {
    guard !helpText.isEmpty else { return }
    if tooltipView == nil {
      let bubble = HoverTooltipBubbleView(text: helpText)
      bubble.alphaValue = 0
      addSubview(bubble)
      tooltipView = bubble
    }
    tooltipView?.text = helpText
    layoutTooltipIfVisible()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.12
      tooltipView?.animator().alphaValue = 1
    }
  }

  private func hideTooltip() {
    guard let tooltipView else { return }
    NSAnimationContext.runAnimationGroup({ context in
      context.duration = 0.10
      tooltipView.animator().alphaValue = 0
    }, completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        guard let self, !self.isHovered else { return }
        self.tooltipView?.removeFromSuperview()
        self.tooltipView = nil
      }
    })
  }

  private func layoutTooltipIfVisible() {
    guard let tooltipView else { return }
    tooltipView.layoutSubtreeIfNeeded()
    let size = tooltipView.fittingSize
    tooltipView.frame = CGRect(
      x: floor((bounds.width - size.width) * 0.5),
      y: bounds.height + 8,
      width: ceil(size.width),
      height: ceil(size.height)
    )
  }
}

@MainActor
final class HoverTooltipIconButton: NSView {
  var symbol: String {
    didSet { updateAppearance() }
  }
  var helpText: String {
    didSet {
      toolTip = helpText
      tooltipView?.text = helpText
    }
  }
  var isSelected: Bool {
    didSet { updateAppearance() }
  }
  var isDisabled: Bool {
    didSet { updateAppearance() }
  }
  var symbolFontSize: CGFloat {
    didSet { updateAppearance() }
  }
  let buttonSize: CGSize
  let cornerRadius: CGFloat
  var tintOverride: NSColor? {
    didSet { updateAppearance() }
  }
  var showsInlineTooltip: Bool
  var isLocked: Bool {
    didSet { updateAppearance() }
  }
  var onAction: () -> Void

  private let imageView = NSImageView()
  private let lockBadgeView = NSView()
  private let lockIconView = NSImageView()
  private var trackingArea: NSTrackingArea?
  private var tooltipView: HoverTooltipBubbleView?
  private var isHovered = false
  private var mouseDownScreenPoint: NSPoint?

  init(
    symbol: String,
    help: String,
    isSelected: Bool,
    isDisabled: Bool = false,
    symbolFontSize: CGFloat = 13,
    size: CGSize = CGSize(width: 26, height: 24),
    cornerRadius: CGFloat = 7,
    tintOverride: NSColor? = nil,
    showsInlineTooltip: Bool = true,
    isLocked: Bool = false,
    action: @escaping () -> Void
  ) {
    self.symbol = symbol
    self.helpText = help
    self.isSelected = isSelected
    self.isDisabled = isDisabled
    self.symbolFontSize = symbolFontSize
    self.buttonSize = size
    self.cornerRadius = cornerRadius
    self.tintOverride = tintOverride
    self.showsInlineTooltip = showsInlineTooltip
    self.isLocked = isLocked
    self.onAction = action

    super.init(frame: CGRect(origin: .zero, size: size))
    wantsLayer = true
    layer?.masksToBounds = false
    toolTip = help

    imageView.imageAlignment = .alignCenter
    imageView.imageScaling = .scaleNone
    imageView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(imageView)

    lockBadgeView.wantsLayer = true
    lockBadgeView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
    lockBadgeView.layer?.cornerRadius = 5.5
    lockBadgeView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(lockBadgeView)

    let lockConfig = NSImage.SymbolConfiguration(pointSize: 7, weight: .bold)
    lockIconView.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)?
      .withSymbolConfiguration(lockConfig)
    lockIconView.contentTintColor = NSColor.white.withAlphaComponent(0.9)
    lockIconView.imageAlignment = .alignCenter
    lockIconView.imageScaling = .scaleNone
    lockIconView.translatesAutoresizingMaskIntoConstraints = true
    lockBadgeView.addSubview(lockIconView)

    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(help)

    updateAppearance()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var wantsDefaultClipping: Bool { false }

  override var intrinsicContentSize: NSSize { buttonSize }
  override var fittingSize: NSSize { buttonSize }

  override func layout() {
    super.layout()
    imageView.frame = bounds
    let badgeSize: CGFloat = 11
    lockBadgeView.frame = CGRect(
      x: bounds.width - badgeSize + 2,
      y: -1,
      width: badgeSize,
      height: badgeSize
    )
    lockIconView.frame = lockBadgeView.bounds
    layoutTooltipIfVisible()
  }

  override func updateTrackingAreas() {
    if let trackingArea {
      removeTrackingArea(trackingArea)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    trackingArea = area
    super.updateTrackingAreas()
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }

  override func mouseEntered(with event: NSEvent) {
    super.mouseEntered(with: event)
    isHovered = true
    if showsInlineTooltip {
      showTooltip()
    }
  }

  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    isHovered = false
    hideTooltip()
  }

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
    guard !isDisabled else { return }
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
      triggerAction()
    }
  }

  override func accessibilityPerformPress() -> Bool {
    guard !isDisabled else { return false }
    triggerAction()
    return true
  }

  private func triggerAction() {
    if #available(macOS 14.0, *) {
      imageView.addSymbolEffect(.bounce)
    }
    onAction()
  }

  private func updateAppearance() {
    let config = NSImage.SymbolConfiguration(pointSize: symbolFontSize, weight: .semibold)
    imageView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: helpText)?
      .withSymbolConfiguration(config)
    let tint = tintOverride ?? (isSelected ? NSColor.controlAccentColor : NSColor.white.withAlphaComponent(0.9))
    imageView.contentTintColor = tint
    lockBadgeView.isHidden = !isLocked
    alphaValue = isDisabled ? 0.45 : 1.0
    setAccessibilityLabel(helpText)
    setAccessibilityEnabled(!isDisabled)
  }

  private func showTooltip() {
    guard !helpText.isEmpty else { return }
    if tooltipView == nil {
      let bubble = HoverTooltipBubbleView(text: helpText)
      bubble.alphaValue = 0
      addSubview(bubble)
      tooltipView = bubble
    }
    tooltipView?.text = helpText
    layoutTooltipIfVisible()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.12
      tooltipView?.animator().alphaValue = 1
    }
  }

  private func hideTooltip() {
    guard let tooltipView else { return }
    NSAnimationContext.runAnimationGroup({ context in
      context.duration = 0.10
      tooltipView.animator().alphaValue = 0
    }, completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        guard let self, !self.isHovered else { return }
        self.tooltipView?.removeFromSuperview()
        self.tooltipView = nil
      }
    })
  }

  private func layoutTooltipIfVisible() {
    guard let tooltipView else { return }
    tooltipView.layoutSubtreeIfNeeded()
    let size = tooltipView.fittingSize
    tooltipView.frame = CGRect(
      x: floor((bounds.width - size.width) * 0.5),
      y: bounds.height + 10,
      width: ceil(size.width),
      height: ceil(size.height)
    )
  }
}

// MARK: - Toolbar Separator

final class ToolbarSeparatorView: NSView {
  private let fillColor: NSColor
  private let heightValue: CGFloat

  init(color: NSColor = NSColor.white.withAlphaComponent(0.18), height: CGFloat = 20) {
    self.fillColor = color
    self.heightValue = height
    super.init(frame: CGRect(x: 0, y: 0, width: 1, height: height))
    wantsLayer = true
    translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      widthAnchor.constraint(equalToConstant: 1),
      heightAnchor.constraint(equalToConstant: height),
    ])
    applyColor()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var intrinsicContentSize: NSSize {
    NSSize(width: 1, height: heightValue)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyColor()
  }

  override func updateLayer() {
    super.updateLayer()
    applyColor()
  }

  private func applyColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = fillColor.cgColor
    }
  }
}

// MARK: - Elevated Color Well

final class ElevatedColorWell: NSColorWell {
  var onColorChange: ((NSColor) -> Void)?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    target = self
    action = #selector(colorWellChanged)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func activate(_ exclusive: Bool) {
    super.activate(exclusive)
    elevateColorPanel()
  }

  override func mouseDown(with event: NSEvent) {
    super.mouseDown(with: event)
    elevateColorPanel()
  }

  @objc
  private func colorWellChanged() {
    let rgb = color.usingColorSpace(.deviceRGB) ?? color
    onColorChange?(rgb)
  }

  private func elevateColorPanel() {
    let panel = NSColorPanel.shared
    panel.level = .screenSaver
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.orderFrontRegardless()
    NSApp.activate(ignoringOtherApps: true)
  }
}

// MARK: - Appearance-Aware Card & Grouped Section Views

final class AppKitCardView: NSView {
  var fillColorProvider: () -> NSColor
  var borderColorProvider: () -> NSColor
  var borderWidthValue: CGFloat
  var cornerRadiusValue: CGFloat

  init(
    cornerRadius: CGFloat = 10,
    borderWidth: CGFloat = 0.5,
    fillColor: @escaping () -> NSColor = { NSColor.quaternarySystemFill },
    borderColor: @escaping () -> NSColor = { NSColor.separatorColor }
  ) {
    self.cornerRadiusValue = cornerRadius
    self.borderWidthValue = borderWidth
    self.fillColorProvider = fillColor
    self.borderColorProvider = borderColor
    super.init(frame: .zero)
    wantsLayer = true
    layer?.cornerRadius = cornerRadius
    layer?.cornerCurve = .continuous
    layer?.borderWidth = borderWidth
    layer?.masksToBounds = true
    applyColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyColors()
  }

  override func updateLayer() {
    super.updateLayer()
    applyColors()
  }

  func applyColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = fillColorProvider().cgColor
      layer?.borderColor = borderColorProvider().cgColor
      layer?.borderWidth = borderWidthValue
      layer?.cornerRadius = cornerRadiusValue
    }
  }
}

final class HairlineDividerView: NSView {
  static func groupedFormSeparatorColor(for appearance: NSAppearance) -> NSColor {
    let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    return isDark
      ? NSColor.white.withAlphaComponent(0.065)
      : NSColor.black.withAlphaComponent(0.045)
  }

  private let colorProvider: ((NSAppearance) -> NSColor)

  init(
    height: CGFloat = 1,
    color: (() -> NSColor)? = nil
  ) {
    if let color {
      self.colorProvider = { _ in color() }
    } else {
      self.colorProvider = { appearance in
        Self.groupedFormSeparatorColor(for: appearance)
      }
    }
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    heightAnchor.constraint(equalToConstant: height).isActive = true
    applyColor()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyColor()
  }

  private func applyColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = colorProvider(effectiveAppearance).cgColor
    }
  }
}

/// Native macOS grouped-settings section backed by `NSBox(.primary)` with subtle grouped-form dividers.
@MainActor
final class GroupedFormSectionView: NSView {
  private let outerStack = NSStackView()
  private let boxView = NSBox()
  private let rowsStack = NSStackView()
  private var rowViews: [NSView] = []
  private(set) var footerLabel: NSTextField?

  init(
    headerTitle: String? = nil,
    headerView: NSView? = nil,
    footerText: String? = nil,
    rows: [NSView] = [],
    rowHorizontalInset: CGFloat = 10,
    rowVerticalInset: CGFloat = 10
  ) {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    outerStack.orientation = .vertical
    outerStack.alignment = .leading
    outerStack.spacing = 6
    outerStack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(outerStack)

    if let headerView {
      let wrapper = NSView()
      wrapper.translatesAutoresizingMaskIntoConstraints = false
      headerView.translatesAutoresizingMaskIntoConstraints = false
      wrapper.addSubview(headerView)
      NSLayoutConstraint.activate([
        headerView.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 10),
        headerView.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -10),
        headerView.topAnchor.constraint(equalTo: wrapper.topAnchor),
        headerView.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
      ])
      outerStack.addArrangedSubview(wrapper)
      wrapper.widthAnchor.constraint(equalTo: outerStack.widthAnchor).isActive = true
    } else if let headerTitle {
      let headerLabel = AppKitUI.makeLabel(
        headerTitle,
        font: .systemFont(ofSize: 13, weight: .semibold),
        color: .labelColor
      )
      let wrapper = NSView()
      wrapper.translatesAutoresizingMaskIntoConstraints = false
      wrapper.addSubview(headerLabel)
      NSLayoutConstraint.activate([
        headerLabel.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 10),
        headerLabel.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -10),
        headerLabel.topAnchor.constraint(equalTo: wrapper.topAnchor),
        headerLabel.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
      ])
      outerStack.addArrangedSubview(wrapper)
      wrapper.widthAnchor.constraint(equalTo: outerStack.widthAnchor).isActive = true
    }

    boxView.boxType = .primary
    boxView.titlePosition = .noTitle
    boxView.contentViewMargins = .zero
    boxView.translatesAutoresizingMaskIntoConstraints = false

    rowsStack.orientation = .vertical
    rowsStack.alignment = .leading
    rowsStack.spacing = 0
    rowsStack.translatesAutoresizingMaskIntoConstraints = false

    if let boxContent = boxView.contentView {
      boxContent.addSubview(rowsStack)
      NSLayoutConstraint.activate([
        rowsStack.leadingAnchor.constraint(equalTo: boxContent.leadingAnchor),
        rowsStack.trailingAnchor.constraint(equalTo: boxContent.trailingAnchor),
        rowsStack.topAnchor.constraint(equalTo: boxContent.topAnchor),
        rowsStack.bottomAnchor.constraint(equalTo: boxContent.bottomAnchor),
      ])
    }

    outerStack.addArrangedSubview(boxView)
    boxView.widthAnchor.constraint(equalTo: outerStack.widthAnchor).isActive = true

    for row in rows {
      addRow(row, horizontalInset: rowHorizontalInset, verticalInset: rowVerticalInset)
    }

    if let footerText, !footerText.isEmpty {
      let footerLabel = AppKitUI.makeWrappingLabel(
        footerText,
        font: .systemFont(ofSize: 11),
        color: .secondaryLabelColor
      )
      self.footerLabel = footerLabel
      let wrapper = NSView()
      wrapper.translatesAutoresizingMaskIntoConstraints = false
      wrapper.addSubview(footerLabel)
      NSLayoutConstraint.activate([
        footerLabel.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 10),
        footerLabel.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -10),
        footerLabel.topAnchor.constraint(equalTo: wrapper.topAnchor),
        footerLabel.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor),
      ])
      outerStack.addArrangedSubview(wrapper)
      wrapper.widthAnchor.constraint(equalTo: outerStack.widthAnchor).isActive = true
    }

    NSLayoutConstraint.activate([
      outerStack.leadingAnchor.constraint(equalTo: leadingAnchor),
      outerStack.trailingAnchor.constraint(equalTo: trailingAnchor),
      outerStack.topAnchor.constraint(equalTo: topAnchor),
      outerStack.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  func addRow(_ row: NSView, horizontalInset: CGFloat = 10, verticalInset: CGFloat = 10) {
    if !rowViews.isEmpty {
      let dividerContainer = NSView()
      dividerContainer.translatesAutoresizingMaskIntoConstraints = false
      let divider = HairlineDividerView()
      dividerContainer.addSubview(divider)
      NSLayoutConstraint.activate([
        divider.leadingAnchor.constraint(equalTo: dividerContainer.leadingAnchor, constant: horizontalInset),
        divider.trailingAnchor.constraint(equalTo: dividerContainer.trailingAnchor, constant: -horizontalInset),
        divider.topAnchor.constraint(equalTo: dividerContainer.topAnchor),
        divider.bottomAnchor.constraint(equalTo: dividerContainer.bottomAnchor),
      ])
      rowsStack.addArrangedSubview(dividerContainer)
      dividerContainer.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
    }

    let container = NSView()
    container.translatesAutoresizingMaskIntoConstraints = false
    row.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(row)
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: horizontalInset),
      row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -horizontalInset),
      row.topAnchor.constraint(equalTo: container.topAnchor, constant: verticalInset),
      row.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -verticalInset),
    ])
    rowsStack.addArrangedSubview(container)
    container.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
    rowViews.append(row)
  }
}

// MARK: - Closure Controls

@MainActor
final class ClosureButton: NSButton {
  private var handler: (() -> Void)?

  init(
    title: String = "",
    image: NSImage? = nil,
    bezelStyle: NSButton.BezelStyle = .rounded,
    onAction: @escaping () -> Void
  ) {
    self.handler = onAction
    super.init(frame: .zero)
    self.title = title
    if let image {
      self.image = image
    }
    self.bezelStyle = bezelStyle
    self.setButtonType(.momentaryPushIn)
    self.target = self
    self.action = #selector(handleAction)
    translatesAutoresizingMaskIntoConstraints = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  @objc
  private func handleAction() {
    handler?()
  }
}

@MainActor
final class ClosureSwitch: NSSwitch {
  private var onToggle: ((Bool) -> Void)?

  init(isOn: Bool, onToggle: @escaping (Bool) -> Void) {
    self.onToggle = onToggle
    super.init(frame: .zero)
    self.state = isOn ? .on : .off
    self.target = self
    self.action = #selector(handleToggle)
    translatesAutoresizingMaskIntoConstraints = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  @objc
  private func handleToggle() {
    onToggle?(state == .on)
  }
}

@MainActor
final class ClosureCheckbox: NSButton {
  private var onToggle: ((Bool) -> Void)?

  init(title: String = "", isOn: Bool, onToggle: @escaping (Bool) -> Void) {
    self.onToggle = onToggle
    super.init(frame: .zero)
    self.setButtonType(.switch)
    self.title = title
    self.state = isOn ? .on : .off
    self.target = self
    self.action = #selector(handleToggle)
    translatesAutoresizingMaskIntoConstraints = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  @objc
  private func handleToggle() {
    onToggle?(state == .on)
  }
}

@MainActor
final class ClosurePopUpButton: NSPopUpButton {
  private var onSelectIndex: ((Int) -> Void)?

  init(titles: [String], selectedIndex: Int, onSelectIndex: @escaping (Int) -> Void) {
    self.onSelectIndex = onSelectIndex
    super.init(frame: .zero, pullsDown: false)
    addItems(withTitles: titles)
    if selectedIndex >= 0, selectedIndex < titles.count {
      selectItem(at: selectedIndex)
    }
    target = self
    action = #selector(handleChange)
    translatesAutoresizingMaskIntoConstraints = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  @objc
  private func handleChange() {
    onSelectIndex?(indexOfSelectedItem)
  }
}

@MainActor
final class ClosureSlider: NSSlider {
  private var onChange: ((Double) -> Void)?
  private let step: Double?

  init(
    value: Double,
    range: ClosedRange<Double>,
    step: Double? = nil,
    onChange: @escaping (Double) -> Void
  ) {
    self.step = step
    self.onChange = onChange
    super.init(frame: .zero)
    minValue = range.lowerBound
    maxValue = range.upperBound
    doubleValue = value
    isContinuous = true
    target = self
    action = #selector(handleChange)
    translatesAutoresizingMaskIntoConstraints = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  @objc
  private func handleChange() {
    var value = doubleValue
    if let step, step > 0 {
      value = (value / step).rounded() * step
      value = min(maxValue, max(minValue, value))
    }
    onChange?(value)
  }
}

// MARK: - AppKit UI Factories

@MainActor
enum AppKitUI {
  static func makeLabel(
    _ text: String,
    font: NSFont = .systemFont(ofSize: NSFont.systemFontSize),
    color: NSColor = .labelColor,
    alignment: NSTextAlignment = .left
  ) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = font
    label.textColor = color
    label.alignment = alignment
    label.lineBreakMode = .byTruncatingTail
    label.translatesAutoresizingMaskIntoConstraints = false
    return label
  }

  static func makeWrappingLabel(
    _ text: String,
    font: NSFont = .systemFont(ofSize: NSFont.systemFontSize),
    color: NSColor = .labelColor,
    alignment: NSTextAlignment = .left
  ) -> NSTextField {
    let label = NSTextField(wrappingLabelWithString: text)
    label.font = font
    label.textColor = color
    label.alignment = alignment
    label.translatesAutoresizingMaskIntoConstraints = false
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return label
  }

  static func makeSymbolImageView(
    _ symbolName: String,
    pointSize: CGFloat,
    weight: NSFont.Weight = .regular,
    tintColor: NSColor? = nil,
    accessibilityDescription: String? = nil
  ) -> NSImageView {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    let imageView = NSImageView()
    imageView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityDescription)?
      .withSymbolConfiguration(config)
    imageView.contentTintColor = tintColor
    imageView.imageAlignment = .alignCenter
    imageView.imageScaling = .scaleNone
    imageView.translatesAutoresizingMaskIntoConstraints = false
    return imageView
  }

  static func makeSpacer(orientation: NSLayoutConstraint.Orientation = .horizontal) -> NSView {
    let spacer = NSView()
    spacer.translatesAutoresizingMaskIntoConstraints = false
    spacer.setContentHuggingPriority(.defaultLow, for: orientation)
    spacer.setContentCompressionResistancePriority(.defaultLow, for: orientation)
    return spacer
  }

  static func makeLabeledRow(
    title: String,
    control: NSView,
    titleWidth: CGFloat? = nil
  ) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 10
    row.translatesAutoresizingMaskIntoConstraints = false

    let label = makeLabel(title, font: .systemFont(ofSize: 13), color: .labelColor)
    if let titleWidth {
      label.widthAnchor.constraint(equalToConstant: titleWidth).isActive = true
    }

    row.addArrangedSubview(label)
    row.addArrangedSubview(makeSpacer())
    row.addArrangedSubview(control)
    return row
  }

  static func makeSwitchRow(
    title: String,
    isOn: Bool,
    isEnabled: Bool = true,
    controlSize: NSControl.ControlSize = .small,
    onToggle: @escaping (Bool) -> Void
  ) -> NSView {
    let toggle = ClosureSwitch(isOn: isOn, onToggle: onToggle)
    toggle.controlSize = controlSize
    toggle.isEnabled = isEnabled
    let row = makeLabeledRow(title: title, control: toggle)
    if !isEnabled {
      row.alphaValue = 0.55
    }
    return row
  }

  static func makeContentUnavailableView(
    symbol: String,
    title: String,
    description: String
  ) -> NSView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 8
    stack.translatesAutoresizingMaskIntoConstraints = false

    let icon = makeSymbolImageView(symbol, pointSize: 28, weight: .regular, tintColor: .secondaryLabelColor)
    let titleLabel = makeLabel(title, font: .systemFont(ofSize: 15, weight: .semibold), color: .labelColor, alignment: .center)
    let descLabel = makeWrappingLabel(description, font: .systemFont(ofSize: 12), color: .secondaryLabelColor, alignment: .center)

    stack.addArrangedSubview(icon)
    stack.addArrangedSubview(titleLabel)
    stack.addArrangedSubview(descLabel)

    let wrapper = NSView()
    wrapper.translatesAutoresizingMaskIntoConstraints = false
    wrapper.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 16),
      stack.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -16),
      stack.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 18),
      stack.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -18),
    ])
    return wrapper
  }

  static func makeScrollableDocumentView(
    content: NSView,
    maxContentWidth: CGFloat? = nil,
    edgeInsets: NSEdgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
  ) -> NSScrollView {
    let scrollView = NSScrollView()
    scrollView.translatesAutoresizingMaskIntoConstraints = false
    scrollView.drawsBackground = false
    scrollView.hasVerticalScroller = true
    scrollView.hasHorizontalScroller = false
    scrollView.autohidesScrollers = true
    scrollView.borderType = .noBorder

    let clipView = FlippedClipView()
    clipView.drawsBackground = false
    scrollView.contentView = clipView

    let documentView = FlippedView()
    documentView.translatesAutoresizingMaskIntoConstraints = false
    scrollView.documentView = documentView

    content.translatesAutoresizingMaskIntoConstraints = false
    documentView.addSubview(content)

    var constraints: [NSLayoutConstraint] = [
      documentView.leadingAnchor.constraint(equalTo: clipView.leadingAnchor),
      documentView.trailingAnchor.constraint(equalTo: clipView.trailingAnchor),
      documentView.topAnchor.constraint(equalTo: clipView.topAnchor),
      documentView.widthAnchor.constraint(equalTo: clipView.widthAnchor),
      content.topAnchor.constraint(equalTo: documentView.topAnchor, constant: edgeInsets.top),
      content.bottomAnchor.constraint(equalTo: documentView.bottomAnchor, constant: -edgeInsets.bottom),
      content.centerXAnchor.constraint(equalTo: documentView.centerXAnchor),
      content.leadingAnchor.constraint(greaterThanOrEqualTo: documentView.leadingAnchor, constant: edgeInsets.left),
      content.trailingAnchor.constraint(lessThanOrEqualTo: documentView.trailingAnchor, constant: -edgeInsets.right),
    ]

    if let maxContentWidth {
      let widthFill = content.widthAnchor.constraint(
        equalTo: documentView.widthAnchor,
        constant: -(edgeInsets.left + edgeInsets.right)
      )
      widthFill.priority = .defaultHigh
      constraints.append(widthFill)
      constraints.append(content.widthAnchor.constraint(lessThanOrEqualToConstant: maxContentWidth))
    } else {
      constraints.append(
        content.widthAnchor.constraint(
          equalTo: documentView.widthAnchor,
          constant: -(edgeInsets.left + edgeInsets.right)
        )
      )
    }

    NSLayoutConstraint.activate(constraints)
    return scrollView
  }
}
