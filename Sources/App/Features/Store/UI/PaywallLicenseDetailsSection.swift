import AppKit

@MainActor
final class PaywallLicenseDetailsSectionView: NSView {
  init(localizer: AppLocalizer) {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 14
    stack.translatesAutoresizingMaskIntoConstraints = false

    // Header row
    let headerRow = NSStackView()
    headerRow.orientation = .horizontal
    headerRow.alignment = .top
    headerRow.spacing = 12
    headerRow.translatesAutoresizingMaskIntoConstraints = false

    let heartIcon = AppKitUI.makeSymbolImageView("heart.circle.fill", pointSize: 28, weight: .semibold, tintColor: .systemOrange)
    NSLayoutConstraint.activate([
      heartIcon.widthAnchor.constraint(equalToConstant: 36),
      heartIcon.heightAnchor.constraint(equalToConstant: 36),
    ])

    let headerTextStack = NSStackView()
    headerTextStack.orientation = .vertical
    headerTextStack.alignment = .leading
    headerTextStack.spacing = 6
    headerTextStack.translatesAutoresizingMaskIntoConstraints = false

    let titleRow = NSStackView(views: [
      AppKitUI.makeLabel(PlanKind.supporter.title(localizer: localizer), font: .systemFont(ofSize: 13.5, weight: .semibold)),
      StoreBadgeChipView(title: PlanKind.supporter.title(localizer: localizer), prominence: .supporter),
    ])
    titleRow.orientation = .horizontal
    titleRow.alignment = .centerY
    titleRow.spacing = 8
    titleRow.translatesAutoresizingMaskIntoConstraints = false

    let subtitleLabel = AppKitUI.makeWrappingLabel(
      String(localized: "Supporter badge and Lifetime features are active.", bundle: localizer.bundle),
      font: .systemFont(ofSize: 12),
      color: .secondaryLabelColor
    )

    headerTextStack.addArrangedSubview(titleRow)
    headerTextStack.addArrangedSubview(subtitleLabel)

    headerRow.addArrangedSubview(heartIcon)
    headerRow.addArrangedSubview(headerTextStack)
    headerRow.addArrangedSubview(AppKitUI.makeSpacer())

    stack.addArrangedSubview(headerRow)
    headerRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    let divider1 = HairlineDividerView()
    stack.addArrangedSubview(divider1)
    divider1.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    // Included paid features 2-column grid
    let featuresSection = NSStackView()
    featuresSection.orientation = .vertical
    featuresSection.alignment = .leading
    featuresSection.spacing = 8
    featuresSection.translatesAutoresizingMaskIntoConstraints = false

    featuresSection.addArrangedSubview(
      AppKitUI.makeLabel(
        String(localized: "Included paid features", bundle: localizer.bundle),
        font: .systemFont(ofSize: 12, weight: .semibold)
      )
    )

    let features = PaidFeature.licenseFeatures
    let gridStack = NSStackView()
    gridStack.orientation = .vertical
    gridStack.alignment = .leading
    gridStack.spacing = 7
    gridStack.translatesAutoresizingMaskIntoConstraints = false

    var index = 0
    while index < features.count {
      let leftItem = makeFeatureItem(features[index], localizer: localizer)
      let rightItem: NSView = (index + 1 < features.count)
        ? makeFeatureItem(features[index + 1], localizer: localizer)
        : NSView()
      rightItem.translatesAutoresizingMaskIntoConstraints = false

      let pairRow = NSStackView(views: [leftItem, rightItem])
      pairRow.orientation = .horizontal
      pairRow.alignment = .centerY
      pairRow.distribution = .fillEqually
      pairRow.spacing = 10
      pairRow.translatesAutoresizingMaskIntoConstraints = false
      gridStack.addArrangedSubview(pairRow)
      pairRow.widthAnchor.constraint(equalTo: gridStack.widthAnchor).isActive = true
      index += 2
    }

    featuresSection.addArrangedSubview(gridStack)
    gridStack.widthAnchor.constraint(equalTo: featuresSection.widthAnchor).isActive = true

    stack.addArrangedSubview(featuresSection)
    featuresSection.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    let divider2 = HairlineDividerView()
    stack.addArrangedSubview(divider2)
    divider2.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    // Billing row
    let billingRow = makeDetailRow(
      icon: "creditcard",
      title: String(localized: "Billing", bundle: localizer.bundle),
      detail: String(localized: "One-time purchase. No subscription renewal.", bundle: localizer.bundle)
    )
    stack.addArrangedSubview(billingRow)
    billingRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    let card = NativeSectionCardView(content: stack)
    addSubview(card)
    NSLayoutConstraint.activate([
      card.leadingAnchor.constraint(equalTo: leadingAnchor),
      card.trailingAnchor.constraint(equalTo: trailingAnchor),
      card.topAnchor.constraint(equalTo: topAnchor),
      card.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  private func makeFeatureItem(_ feature: PaidFeature, localizer: AppLocalizer) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 7
    row.translatesAutoresizingMaskIntoConstraints = false

    let icon = AppKitUI.makeSymbolImageView(feature.symbolName, pointSize: 11, weight: .semibold, tintColor: .secondaryLabelColor)
    icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
    let label = AppKitUI.makeLabel(feature.title(localizer: localizer), font: .systemFont(ofSize: 11.5), color: .labelColor)
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    row.addArrangedSubview(icon)
    row.addArrangedSubview(label)
    return row
  }

  private func makeDetailRow(icon: String, title: String, detail: String) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .top
    row.spacing = 10
    row.translatesAutoresizingMaskIntoConstraints = false

    let iconView = AppKitUI.makeSymbolImageView(icon, pointSize: 12, weight: .semibold, tintColor: .secondaryLabelColor)
    NSLayoutConstraint.activate([
      iconView.widthAnchor.constraint(equalToConstant: 18),
      iconView.heightAnchor.constraint(equalToConstant: 18),
    ])

    let textStack = NSStackView(views: [
      AppKitUI.makeLabel(title, font: .systemFont(ofSize: 12, weight: .semibold)),
      AppKitUI.makeWrappingLabel(detail, font: .systemFont(ofSize: 11), color: .secondaryLabelColor),
    ])
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 2
    textStack.translatesAutoresizingMaskIntoConstraints = false

    row.addArrangedSubview(iconView)
    row.addArrangedSubview(textStack)
    row.addArrangedSubview(AppKitUI.makeSpacer())
    return row
  }
}
