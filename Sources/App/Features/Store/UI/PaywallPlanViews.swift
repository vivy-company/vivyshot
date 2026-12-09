import AppKit
import StoreKit

enum PlanKind: String, CaseIterable, Identifiable {
  case lifetime
  case supporter

  static let displayOrder: [PlanKind] = [.lifetime, .supporter]

  var id: String { rawValue }

  var title: String {
    title(localizer: AppLocalizer.shared)
  }

  var detail: String {
    detail(localizer: AppLocalizer.shared)
  }

  var badge: String? {
    badge(localizer: AppLocalizer.shared)
  }

  func title(localizer: AppLocalizer) -> String {
    switch self {
    case .lifetime:
      return String(localized: "Lifetime", bundle: localizer.bundle)
    case .supporter:
      return String(localized: "Supporter", bundle: localizer.bundle)
    }
  }

  func detail(localizer: AppLocalizer) -> String {
    switch self {
    case .lifetime:
      return String(localized: "Unlock capture effects, overlays, GIF, statistics, HEVC, 60 fps, and high-bitrate exports.", bundle: localizer.bundle)
    case .supporter:
      return String(localized: "Everything in Lifetime, plus a supporter badge and extra support for independent development.", bundle: localizer.bundle)
    }
  }

  func badge(localizer: AppLocalizer) -> String? {
    switch self {
    case .lifetime:
      return nil
    case .supporter:
      return String(localized: "Supporter", bundle: localizer.bundle)
    }
  }
}

@MainActor
final class PlanSelectionCardView: NSView {
  private let cardView: AppKitCardView
  private let onSelect: () -> Void

  init(
    product: Product,
    plan: PlanKind,
    localizer: AppLocalizer,
    isSelected: Bool,
    isOwned: Bool,
    onSelect: @escaping () -> Void
  ) {
    self.onSelect = onSelect
    cardView = AppKitCardView(
      cornerRadius: 18,
      borderWidth: isSelected ? 3 : 0.5,
      fillColor: { paywallCardFillColor },
      borderColor: { isSelected ? NSColor.controlAccentColor : paywallCardBorderColor }
    )
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    cardView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(cardView)

    let outerRow = NSStackView()
    outerRow.orientation = .horizontal
    outerRow.alignment = .top
    outerRow.spacing = 12
    outerRow.translatesAutoresizingMaskIntoConstraints = false
    cardView.addSubview(outerRow)

    let textStack = NSStackView()
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 3
    textStack.translatesAutoresizingMaskIntoConstraints = false

    let titleRow = NSStackView()
    titleRow.orientation = .horizontal
    titleRow.alignment = .firstBaseline
    titleRow.spacing = 8
    titleRow.translatesAutoresizingMaskIntoConstraints = false

    titleRow.addArrangedSubview(
      AppKitUI.makeLabel(plan.title(localizer: localizer), font: .systemFont(ofSize: 13.5, weight: .semibold))
    )

    if let badge = plan.badge(localizer: localizer) {
      let badgePill = AppKitCardView(
        cornerRadius: 8,
        borderWidth: 0,
        fillColor: { NSColor.quaternaryLabelColor },
        borderColor: { .clear }
      )
      badgePill.translatesAutoresizingMaskIntoConstraints = false
      let badgeLabel = AppKitUI.makeLabel(
        badge,
        font: .systemFont(ofSize: 10, weight: .medium),
        color: .secondaryLabelColor
      )
      badgePill.addSubview(badgeLabel)
      NSLayoutConstraint.activate([
        badgeLabel.leadingAnchor.constraint(equalTo: badgePill.leadingAnchor, constant: 7),
        badgeLabel.trailingAnchor.constraint(equalTo: badgePill.trailingAnchor, constant: -7),
        badgeLabel.topAnchor.constraint(equalTo: badgePill.topAnchor, constant: 2),
        badgeLabel.bottomAnchor.constraint(equalTo: badgePill.bottomAnchor, constant: -2),
      ])
      titleRow.addArrangedSubview(badgePill)
    }

    let priceText: String
    if isOwned {
      priceText = String(localized: "Owned", bundle: localizer.bundle)
    } else {
      priceText = String(format: String(localized: "%@ one time", bundle: localizer.bundle), product.displayPrice)
    }

    let priceLabel = AppKitUI.makeLabel(priceText, font: .systemFont(ofSize: 13), color: .labelColor)
    let detailLabel = AppKitUI.makeWrappingLabel(
      plan.detail(localizer: localizer),
      font: .systemFont(ofSize: 12),
      color: .secondaryLabelColor
    )

    textStack.addArrangedSubview(titleRow)
    textStack.addArrangedSubview(priceLabel)
    textStack.addArrangedSubview(detailLabel)

    let symbolName: String = isOwned ? "checkmark.seal.fill" : (isSelected ? "checkmark.circle.fill" : "circle")
    let symbolColor: NSColor = (isOwned || isSelected)
      ? .controlAccentColor
      : NSColor.secondaryLabelColor.withAlphaComponent(0.5)
    let selectionIcon = AppKitUI.makeSymbolImageView(symbolName, pointSize: 18, weight: .regular, tintColor: symbolColor)
    selectionIcon.setContentHuggingPriority(.required, for: .horizontal)

    outerRow.addArrangedSubview(textStack)
    outerRow.addArrangedSubview(AppKitUI.makeSpacer())
    outerRow.addArrangedSubview(selectionIcon)

    NSLayoutConstraint.activate([
      cardView.leadingAnchor.constraint(equalTo: leadingAnchor),
      cardView.trailingAnchor.constraint(equalTo: trailingAnchor),
      cardView.topAnchor.constraint(equalTo: topAnchor),
      cardView.bottomAnchor.constraint(equalTo: bottomAnchor),
      outerRow.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 14),
      outerRow.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -14),
      outerRow.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 12),
      outerRow.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -12),
    ])

    setAccessibilityElement(true)
    setAccessibilityRole(.radioButton)
    setAccessibilityLabel("\(plan.title(localizer: localizer)), \(priceText)")
    setAccessibilityValue(isSelected as NSNumber)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func mouseUp(with event: NSEvent) {
    let local = convert(event.locationInWindow, from: nil)
    if bounds.contains(local) {
      onSelect()
    }
  }

  override func accessibilityPerformPress() -> Bool {
    onSelect()
    return true
  }
}

@MainActor
final class NativeSectionCardView: NSView {
  private let cardView: AppKitCardView

  init(padding: CGFloat = 14, content: NSView) {
    cardView = AppKitCardView(
      cornerRadius: 14,
      borderWidth: 0.5,
      fillColor: { paywallCardFillColor },
      borderColor: { paywallCardBorderColor }
    )
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    cardView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(cardView)

    content.translatesAutoresizingMaskIntoConstraints = false
    cardView.addSubview(content)

    NSLayoutConstraint.activate([
      cardView.leadingAnchor.constraint(equalTo: leadingAnchor),
      cardView.trailingAnchor.constraint(equalTo: trailingAnchor),
      cardView.topAnchor.constraint(equalTo: topAnchor),
      cardView.bottomAnchor.constraint(equalTo: bottomAnchor),
      content.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: padding),
      content.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -padding),
      content.topAnchor.constraint(equalTo: cardView.topAnchor, constant: padding),
      content.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -padding),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }
}

var paywallCardFillColor: NSColor {
  NSColor.controlBackgroundColor
}

var paywallCardBorderColor: NSColor {
  NSColor.labelColor.withAlphaComponent(0.16)
}
