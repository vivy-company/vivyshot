import AppKit

@MainActor
final class StoreBadgeChipView: NSView {
  enum Prominence {
    case free
    case lifetime
    case supporter
  }

  private let prominence: Prominence
  private let label = NSTextField(labelWithString: "")

  init(title: String, prominence: Prominence) {
    self.prominence = prominence
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.borderWidth = 1
    layer?.masksToBounds = true

    label.stringValue = title
    label.font = .systemFont(ofSize: 11, weight: .semibold)
    label.translatesAutoresizingMaskIntoConstraints = false
    addSubview(label)

    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
      label.topAnchor.constraint(equalTo: topAnchor, constant: 4),
      label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
    ])

    applyAppearance()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func layout() {
    super.layout()
    layer?.cornerRadius = bounds.height * 0.5
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyAppearance()
  }

  private func applyAppearance() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      label.textColor = foregroundColor
      layer?.backgroundColor = backgroundColor.cgColor
      layer?.borderColor = borderColor.cgColor
    }
  }

  private var foregroundColor: NSColor {
    switch prominence {
    case .free:
      return .secondaryLabelColor
    case .lifetime:
      return .controlAccentColor
    case .supporter:
      return .systemOrange
    }
  }

  private var backgroundColor: NSColor {
    switch prominence {
    case .free:
      return NSColor.secondaryLabelColor.withAlphaComponent(0.1)
    case .lifetime:
      return NSColor.controlAccentColor.withAlphaComponent(0.12)
    case .supporter:
      return NSColor.systemOrange.withAlphaComponent(0.14)
    }
  }

  private var borderColor: NSColor {
    switch prominence {
    case .free:
      return NSColor.secondaryLabelColor.withAlphaComponent(0.14)
    case .lifetime:
      return NSColor.controlAccentColor.withAlphaComponent(0.22)
    case .supporter:
      return NSColor.systemOrange.withAlphaComponent(0.24)
    }
  }
}
