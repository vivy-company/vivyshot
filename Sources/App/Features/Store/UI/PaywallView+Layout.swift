import AppKit

@MainActor
extension PaywallViewController {
  func rebuildUI() {
    for subview in contentStack.arrangedSubviews {
      contentStack.removeArrangedSubview(subview)
      subview.removeFromSuperview()
    }

    if storeManager.hasSupporterBadge {
      let details = PaywallLicenseDetailsSectionView(localizer: localizer)
      contentStack.addArrangedSubview(details)
      details.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
    } else {
      let comparison = makeComparisonSection()
      contentStack.addArrangedSubview(comparison)
      comparison.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

      let plans = makePlanSection()
      contentStack.addArrangedSubview(plans)
      plans.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
    }

    rebuildFooter()
    updateSuccessOverlay()
  }

  func makeComparisonSection() -> NSView {
    let section = NSStackView()
    section.orientation = .vertical
    section.alignment = .leading
    section.spacing = 10
    section.translatesAutoresizingMaskIntoConstraints = false

    let header = makeSectionHeader(
      title: localized("Compare plans"),
      subtitle: localized("Try Pro features before buying. Your first Pro export is free.")
    )
    section.addArrangedSubview(header)
    header.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true

    let table = ComparisonTableView(rows: comparisonRows, localizer: localizer)
    let card = NativeSectionCardView(padding: 0, content: table)
    section.addArrangedSubview(card)
    card.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true

    return section
  }

  func makePlanSection() -> NSView {
    let section = NSStackView()
    section.orientation = .vertical
    section.alignment = .leading
    section.spacing = 10
    section.translatesAutoresizingMaskIntoConstraints = false

    let header = makeSectionHeader(title: localized("Choose a license"))
    section.addArrangedSubview(header)
    header.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true

    if availablePlans.isEmpty {
      let spinner = NSProgressIndicator()
      spinner.style = .spinning
      spinner.controlSize = .small
      spinner.startAnimation(nil)
      spinner.translatesAutoresizingMaskIntoConstraints = false

      let loadingLabel = AppKitUI.makeLabel(localized("Loading plans..."), color: .secondaryLabelColor)
      let row = NSStackView(views: [spinner, loadingLabel])
      row.orientation = .horizontal
      row.alignment = .centerY
      row.spacing = 10
      row.translatesAutoresizingMaskIntoConstraints = false

      let wrapper = NSView()
      wrapper.translatesAutoresizingMaskIntoConstraints = false
      wrapper.addSubview(row)
      NSLayoutConstraint.activate([
        wrapper.heightAnchor.constraint(greaterThanOrEqualToConstant: 82),
        row.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
        row.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
      ])

      let card = NativeSectionCardView(content: wrapper)
      section.addArrangedSubview(card)
      card.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
    } else {
      let cardsStack = NSStackView()
      cardsStack.orientation = .vertical
      cardsStack.alignment = .leading
      cardsStack.spacing = 12
      cardsStack.translatesAutoresizingMaskIntoConstraints = false

      for plan in availablePlans {
        guard let product = product(for: plan) else { continue }
        let card = PlanSelectionCardView(
          product: product,
          plan: plan,
          localizer: localizer,
          isSelected: selectedPlan == plan,
          isOwned: isOwned(plan)
        ) { [weak self] in
          self?.selectedPlan = plan
          self?.rebuildUI()
        }
        cardsStack.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: cardsStack.widthAnchor).isActive = true
      }

      section.addArrangedSubview(cardsStack)
      cardsStack.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
    }

    return section
  }

  func rebuildFooter() {
    for subview in footerContainer.subviews {
      subview.removeFromSuperview()
    }

    let topDivider = HairlineDividerView(color: { NSColor.separatorColor.withAlphaComponent(0.55) })
    footerContainer.addSubview(topDivider)

    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 5
    stack.translatesAutoresizingMaskIntoConstraints = false
    footerContainer.addSubview(stack)

    if shouldShowPurchaseButton {
      let button = makePurchaseButton()
      stack.addArrangedSubview(button)
      button.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    let supportRow = makeFooterSupportRow()
    stack.addArrangedSubview(supportRow)

    if !storeManager.hasSupporterBadge {
      let footnote = AppKitUI.makeLabel(
        localized("One-time purchase. No subscription renewal."),
        font: .systemFont(ofSize: 10),
        color: .tertiaryLabelColor,
        alignment: .center
      )
      stack.addArrangedSubview(footnote)
    }

    NSLayoutConstraint.activate([
      topDivider.leadingAnchor.constraint(equalTo: footerContainer.leadingAnchor),
      topDivider.trailingAnchor.constraint(equalTo: footerContainer.trailingAnchor),
      topDivider.topAnchor.constraint(equalTo: footerContainer.topAnchor),

      stack.leadingAnchor.constraint(equalTo: footerContainer.leadingAnchor, constant: 20),
      stack.trailingAnchor.constraint(equalTo: footerContainer.trailingAnchor, constant: -20),
      stack.topAnchor.constraint(equalTo: footerContainer.topAnchor, constant: 10),
      stack.bottomAnchor.constraint(equalTo: footerContainer.bottomAnchor, constant: -8),
    ])
  }

  func makePurchaseButton() -> NSView {
    let isPurchasing = storeManager.purchaseState == .purchasing
    let button = ClosureButton(title: isPurchasing ? localized("Processing...") : purchaseButtonTitle) { [weak self] in
      guard let self, let product = self.selectedProduct, self.storeManager.purchaseState != .purchasing else { return }
      Task { await self.storeManager.purchase(product) }
    }
    button.bezelColor = .controlAccentColor
    button.controlSize = .large
    button.font = .systemFont(ofSize: 13, weight: .semibold)
    button.isEnabled = selectedProduct != nil && !isSelectedPlanAlreadyOwned && !isPurchasing
    button.heightAnchor.constraint(equalToConstant: 32).isActive = true
    return button
  }

  func makeFooterSupportRow() -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 6
    row.translatesAutoresizingMaskIntoConstraints = false

    row.addArrangedSubview(makeRestoreButton())
    row.addArrangedSubview(makeDotSeparator())
    row.addArrangedSubview(makeLegalLink(title: "Terms", urlString: "https://vivyshot.com/terms"))
    row.addArrangedSubview(makeDotSeparator())
    row.addArrangedSubview(makeLegalLink(title: "Privacy", urlString: "https://vivyshot.com/privacy"))
    row.addArrangedSubview(makeDotSeparator())
    row.addArrangedSubview(makeLegalLink(title: "Refund", urlString: "https://vivyshot.com/refund"))
    return row
  }

  func makeDotSeparator() -> NSView {
    AppKitUI.makeLabel("•", font: .systemFont(ofSize: 11), color: .tertiaryLabelColor)
  }

  func makeRestoreButton() -> NSView {
    let isRestoring = storeManager.restoreState == .restoring
    let button = ClosureButton(
      title: isRestoring ? localized("Restoring...") : localized("Restore Purchases"),
      bezelStyle: .inline
    ) { [weak self] in
      guard let self else { return }
      Task { await self.storeManager.restorePurchases() }
    }
    button.isBordered = false
    button.image = NSImage(systemSymbolName: "arrow.clockwise.circle", accessibilityDescription: nil)
    button.imagePosition = .imageLeading
    button.font = .systemFont(ofSize: 11, weight: .semibold)
    button.contentTintColor = .secondaryLabelColor
    button.isEnabled = !isRestoring
    return button
  }

  func makeLegalLink(title: String, urlString: String) -> NSView {
    let button = ClosureButton(title: title, bezelStyle: .inline) {
      if let url = URL(string: urlString) {
        NSWorkspace.shared.open(url)
      }
    }
    button.isBordered = false
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 11),
      .foregroundColor: NSColor.secondaryLabelColor,
      .underlineStyle: NSUnderlineStyle.single.rawValue,
    ]
    button.attributedTitle = NSAttributedString(string: title, attributes: attrs)
    return button
  }

  func makeSectionHeader(title: String, subtitle: String? = nil) -> NSView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 3
    stack.translatesAutoresizingMaskIntoConstraints = false

    stack.addArrangedSubview(AppKitUI.makeLabel(title, font: .systemFont(ofSize: 13.5, weight: .semibold)))
    if let subtitle {
      stack.addArrangedSubview(AppKitUI.makeWrappingLabel(subtitle, font: .systemFont(ofSize: 12), color: .secondaryLabelColor))
    }
    return stack
  }

  func updateSuccessOverlay() {
    guard showSuccess else {
      successOverlayView?.removeFromSuperview()
      successOverlayView = nil
      return
    }
    guard successOverlayView == nil else {
      return
    }

    let overlay = NSView()
    overlay.wantsLayer = true
    overlay.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.45).cgColor
    overlay.alphaValue = 0
    overlay.translatesAutoresizingMaskIntoConstraints = false

    let card = NSVisualEffectView()
    card.material = .popover
    card.blendingMode = .withinWindow
    card.state = .active
    card.wantsLayer = true
    card.layer?.cornerRadius = 18
    card.layer?.cornerCurve = .continuous
    card.layer?.masksToBounds = true
    card.translatesAutoresizingMaskIntoConstraints = false

    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false

    let icon = AppKitUI.makeSymbolImageView("checkmark.circle.fill", pointSize: 48, weight: .regular, tintColor: .systemGreen)
    let titleLabel = AppKitUI.makeLabel(successTitle, font: .systemFont(ofSize: 16, weight: .semibold), alignment: .center)
    let subtitleLabel = AppKitUI.makeWrappingLabel(successSubtitle, font: .systemFont(ofSize: 12), color: .secondaryLabelColor, alignment: .center)

    stack.addArrangedSubview(icon)
    stack.addArrangedSubview(titleLabel)
    stack.addArrangedSubview(subtitleLabel)
    card.addSubview(stack)
    overlay.addSubview(card)
    view.addSubview(overlay)

    NSLayoutConstraint.activate([
      overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      overlay.topAnchor.constraint(equalTo: view.topAnchor),
      overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),

      card.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
      card.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
      card.widthAnchor.constraint(lessThanOrEqualTo: overlay.widthAnchor, constant: -48),

      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 28),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28),
    ])

    successOverlayView = overlay
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.25
      overlay.animator().alphaValue = 1
    }
  }

  var sheetWidth: CGFloat { 520 }
  var sheetHeight: CGFloat { storeManager.hasSupporterBadge ? 360 : 720 }

  func localized(_ value: String.LocalizationValue) -> String {
    localizer.string(value)
  }
}
