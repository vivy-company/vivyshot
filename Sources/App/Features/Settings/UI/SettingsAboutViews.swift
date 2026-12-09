import AppKit

@MainActor
final class AboutLinkRowView: NSView {
  private let url: URL
  private var trackingArea: NSTrackingArea?
  private var isHovered = false

  init(
    title: String,
    subtitle: String? = nil,
    systemImage: String? = nil,
    assetImage: String? = nil,
    url: URL
  ) {
    self.url = url
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.cornerRadius = 6
    layer?.cornerCurve = .continuous

    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 14
    row.translatesAutoresizingMaskIntoConstraints = false
    addSubview(row)

    let iconContainer = NSView()
    iconContainer.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      iconContainer.widthAnchor.constraint(equalToConstant: 28),
      iconContainer.heightAnchor.constraint(equalToConstant: 28),
    ])

    if let assetImage, let image = NSImage(named: assetImage) {
      let imageView = NSImageView(image: image)
      imageView.imageScaling = .scaleProportionallyUpOrDown
      imageView.wantsLayer = true
      imageView.layer?.cornerRadius = 6
      imageView.layer?.cornerCurve = .continuous
      imageView.layer?.masksToBounds = true
      imageView.translatesAutoresizingMaskIntoConstraints = false
      iconContainer.addSubview(imageView)
      NSLayoutConstraint.activate([
        imageView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor),
        imageView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor),
        imageView.topAnchor.constraint(equalTo: iconContainer.topAnchor),
        imageView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor),
      ])
    } else if let systemImage {
      let icon = AppKitUI.makeSymbolImageView(systemImage, pointSize: 18, weight: .regular, tintColor: .controlAccentColor)
      iconContainer.addSubview(icon)
      NSLayoutConstraint.activate([
        icon.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
        icon.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
      ])
    }

    let textStack = NSStackView()
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 2
    textStack.translatesAutoresizingMaskIntoConstraints = false
    textStack.addArrangedSubview(AppKitUI.makeLabel(title, font: .systemFont(ofSize: 13), color: .controlAccentColor))
    if let subtitle {
      textStack.addArrangedSubview(AppKitUI.makeWrappingLabel(subtitle, font: .systemFont(ofSize: 11), color: .secondaryLabelColor))
    }

    row.addArrangedSubview(iconContainer)
    row.addArrangedSubview(textStack)
    row.addArrangedSubview(AppKitUI.makeSpacer())

    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor, constant: 2),
      row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
    ])

    setAccessibilityElement(true)
    setAccessibilityRole(.link)
    setAccessibilityLabel(title)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func resetCursorRects() {
    addCursorRect(bounds, cursor: .pointingHand)
  }

  override func updateTrackingAreas() {
    if let trackingArea {
      removeTrackingArea(trackingArea)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    trackingArea = area
    super.updateTrackingAreas()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyHoverAppearance()
  }

  override func mouseEntered(with event: NSEvent) {
    super.mouseEntered(with: event)
    isHovered = true
    applyHoverAppearance()
  }

  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    isHovered = false
    applyHoverAppearance()
  }

  private func applyHoverAppearance() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.backgroundColor = isHovered
        ? NSColor.labelColor.withAlphaComponent(0.04).cgColor
        : NSColor.clear.cgColor
    }
  }

  override func mouseUp(with event: NSEvent) {
    let local = convert(event.locationInWindow, from: nil)
    if bounds.contains(local) {
      NSWorkspace.shared.open(url)
    }
  }

  override func accessibilityPerformPress() -> Bool {
    NSWorkspace.shared.open(url)
    return true
  }
}
