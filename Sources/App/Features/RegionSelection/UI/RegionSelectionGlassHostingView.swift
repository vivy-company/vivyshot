import AppKit

/// Pure AppKit glass/material host that lets selection toolbar tooltips overflow without clipping.
@MainActor
final class RegionSelectionGlassContainerView<Content: NSView>: NSView {
  private(set) var contentView: Content
  private let shellView: NSView
  private let cornerRadius: CGFloat

  init(contentView: Content, cornerRadius: CGFloat = 26) {
    self.contentView = contentView
    self.cornerRadius = cornerRadius

    if #available(macOS 26.0, *) {
      let glassView = NSGlassEffectView()
      glassView.style = .regular
      glassView.cornerRadius = cornerRadius
      shellView = glassView
    } else {
      let visualEffectView = NSVisualEffectView()
      visualEffectView.blendingMode = .behindWindow
      visualEffectView.material = .hudWindow
      visualEffectView.state = .active
      visualEffectView.wantsLayer = true
      visualEffectView.layer?.cornerRadius = cornerRadius
      visualEffectView.layer?.cornerCurve = .continuous
      visualEffectView.layer?.masksToBounds = true
      shellView = visualEffectView
    }

    super.init(frame: .zero)
    configureTransparentHost()
    // The glass shell provides the material; the AppKit content sits on top as a sibling rather
    // than the glass's clipped contentView, so hover tooltips can overflow the toolbar bounds
    // instead of being clipped to the glass shape.
    addSubview(shellView)
    addSubview(contentView)
  }

  func replaceContentView(_ newContentView: Content) {
    contentView.removeFromSuperview()
    contentView = newContentView
    configureContentView()
    addSubview(contentView)
    contentView.frame = bounds
    invalidateIntrinsicContentSize()
    needsLayout = true
  }

  // Allow hover tooltips to draw outside the toolbar/glass bounds.
  override var wantsDefaultClipping: Bool {
    false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var isOpaque: Bool {
    false
  }

  override var fittingSize: NSSize {
    contentView.layoutSubtreeIfNeeded()
    return contentView.fittingSize
  }

  override var intrinsicContentSize: NSSize {
    fittingSize
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    configureTransparentHost()
  }

  override func layout() {
    super.layout()
    shellView.frame = bounds
    if #available(macOS 26.0, *), let glassView = shellView as? NSGlassEffectView {
      glassView.cornerRadius = cornerRadius
    } else {
      shellView.layer?.cornerRadius = cornerRadius
    }
    contentView.frame = bounds
  }

  private func configureTransparentHost() {
    translatesAutoresizingMaskIntoConstraints = true
    wantsLayer = true
    layer?.backgroundColor = NSColor.clear.cgColor
    layer?.isOpaque = false
    layer?.masksToBounds = false
    configureContentView()
  }

  private func configureContentView() {
    contentView.translatesAutoresizingMaskIntoConstraints = true
    contentView.wantsLayer = true
    contentView.layer?.backgroundColor = NSColor.clear.cgColor
    contentView.layer?.isOpaque = false
    contentView.layer?.masksToBounds = false
  }
}
