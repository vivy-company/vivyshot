import AppKit
import QuartzCore

/// Pure AppKit preview and recording overlay for captured keystroke labels.
@MainActor
final class KeystrokeOverlayGlassCapsuleView: NSView {
  var text: String {
    didSet { updateLabelAndLayout() }
  }
  var style: KeystrokeStyle {
    didSet {
      rebuildBackgroundIfNeeded()
      updateLabelAndLayout()
    }
  }
  var size: KeystrokeSize {
    didSet { updateLabelAndLayout() }
  }
  let showsResizeGrip: Bool

  private var backgroundView: NSView?
  private let outerBorderLayer = CAShapeLayer()
  private let innerBorderLayer = CAShapeLayer()
  private let fallbackGradientLayer = CAGradientLayer()
  private let label = NSTextField(labelWithString: "")
  private let resizeGripView = KeystrokeResizeGripView()

  init(
    text: String,
    style: KeystrokeStyle,
    size: KeystrokeSize,
    showsResizeGrip: Bool
  ) {
    self.text = text
    self.style = style
    self.size = size
    self.showsResizeGrip = showsResizeGrip
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowRadius = 10
    layer?.shadowOffset = CGSize(width: 0, height: -4)

    outerBorderLayer.fillColor = nil
    outerBorderLayer.lineWidth = 1
    innerBorderLayer.fillColor = nil
    innerBorderLayer.lineWidth = 1

    fallbackGradientLayer.startPoint = CGPoint(x: 0.5, y: 1)
    fallbackGradientLayer.endPoint = CGPoint(x: 0.5, y: 0)

    label.alignment = .center
    label.textColor = .white
    label.maximumNumberOfLines = 1
    label.lineBreakMode = .byTruncatingTail
    label.translatesAutoresizingMaskIntoConstraints = true
    addSubview(label)

    resizeGripView.translatesAutoresizingMaskIntoConstraints = true
    resizeGripView.isHidden = !showsResizeGrip
    addSubview(resizeGripView)

    rebuildBackgroundIfNeeded()
    updateLabelAndLayout()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override func layout() {
    super.layout()
    let radius = min(bounds.height * 0.5, 22)

    CATransaction.begin()
    CATransaction.setDisableActions(true)

    if let backgroundView {
      backgroundView.frame = bounds
      if #available(macOS 26.0, *), let glassView = backgroundView as? NSGlassEffectView {
        glassView.cornerRadius = radius
      } else {
        backgroundView.layer?.cornerRadius = radius
        fallbackGradientLayer.frame = backgroundView.bounds
        fallbackGradientLayer.cornerRadius = radius
      }
    }

    outerBorderLayer.frame = bounds
    outerBorderLayer.path = CGPath(
      roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
      cornerWidth: radius,
      cornerHeight: radius,
      transform: nil
    )

    innerBorderLayer.frame = bounds
    let innerRect = bounds.insetBy(dx: 2.5, dy: 2.5)
    let innerRadius = max(0, radius - 2.5)
    if innerRect.width > 0, innerRect.height > 0 {
      innerBorderLayer.path = CGPath(
        roundedRect: innerRect,
        cornerWidth: innerRadius,
        cornerHeight: innerRadius,
        transform: nil
      )
    } else {
      innerBorderLayer.path = nil
    }

    CATransaction.commit()

    let horizontalPad = max(14, bounds.height * 0.32)
    let fontSize = max(
      13,
      min(bounds.height * fontScale, bounds.width / CGFloat(max(4, text.count)) * 1.8)
    )
    label.font = .monospacedSystemFont(ofSize: fontSize, weight: .semibold)
    label.sizeToFit()
    let labelHeight = ceil(label.fittingSize.height)
    label.frame = CGRect(
      x: horizontalPad,
      y: floor((bounds.height - labelHeight) * 0.5),
      width: max(0, bounds.width - horizontalPad * 2),
      height: labelHeight
    )

    resizeGripView.frame = CGRect(
      x: bounds.width - 22,
      y: 7,
      width: 14,
      height: 14
    )
  }

  private var fontScale: CGFloat {
    switch size {
    case .small:
      return 0.30
    case .medium:
      return 0.36
    case .large:
      return 0.42
    }
  }

  private func rebuildBackgroundIfNeeded() {
    backgroundView?.removeFromSuperview()
    backgroundView = nil
    outerBorderLayer.removeFromSuperlayer()
    innerBorderLayer.removeFromSuperlayer()
    fallbackGradientLayer.removeFromSuperlayer()

    layer?.shadowOpacity = style == .glass ? 0.24 : 0.10

    let bg: NSView
    switch style {
    case .compact:
      let solid = NSView()
      solid.wantsLayer = true
      solid.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
      solid.layer?.masksToBounds = true
      bg = solid
      outerBorderLayer.strokeColor = NSColor.white.withAlphaComponent(0.16).cgColor
      innerBorderLayer.strokeColor = nil

    case .glass:
      if #available(macOS 26.0, *) {
        let glass = NSGlassEffectView()
        glass.style = .regular
        glass.tintColor = NSColor.white.withAlphaComponent(0.08)
        if #available(macOS 27.0, *) {
          glass.effectIsInteractive = showsResizeGrip
        }
        bg = glass
        outerBorderLayer.strokeColor = NSColor.white.withAlphaComponent(0.46).cgColor
        innerBorderLayer.strokeColor = NSColor.white.withAlphaComponent(0.12).cgColor
      } else {
        let effect = NSVisualEffectView()
        effect.blendingMode = .withinWindow
        effect.material = .hudWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.masksToBounds = true
        fallbackGradientLayer.colors = [
          NSColor.white.withAlphaComponent(0.30).cgColor,
          NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor,
          NSColor.black.withAlphaComponent(0.28).cgColor,
        ]
        effect.layer?.addSublayer(fallbackGradientLayer)
        bg = effect
        outerBorderLayer.strokeColor = NSColor.white.withAlphaComponent(0.40).cgColor
        innerBorderLayer.strokeColor = NSColor.white.withAlphaComponent(0.10).cgColor
      }
    }

    bg.translatesAutoresizingMaskIntoConstraints = true
    addSubview(bg, positioned: .below, relativeTo: label)
    backgroundView = bg
    layer?.addSublayer(outerBorderLayer)
    if innerBorderLayer.strokeColor != nil {
      layer?.addSublayer(innerBorderLayer)
    }

    resizeGripView.strokeAlpha = style == .glass ? 0.50 : 0.34
    needsLayout = true
  }

  private func updateLabelAndLayout() {
    label.stringValue = text
    needsLayout = true
  }
}

private final class KeystrokeResizeGripView: NSView {
  var strokeAlpha: CGFloat = 0.5 {
    didSet { needsDisplay = true }
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    let path = NSBezierPath()
    path.lineCapStyle = .round
    path.lineWidth = 1.2
    for offset in stride(from: CGFloat(4), through: CGFloat(12), by: CGFloat(4)) {
      path.move(to: CGPoint(x: bounds.maxX - offset, y: bounds.minY))
      path.line(to: CGPoint(x: bounds.maxX, y: bounds.minY + offset))
    }
    NSColor.white.withAlphaComponent(strokeAlpha).setStroke()
    path.stroke()
  }
}
