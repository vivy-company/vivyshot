import AppKit
import Combine
import QuartzCore

@MainActor
final class StoreSettingsViewController: NSViewController {
  private let storeManager: StoreManager
  private let localizer: AppLocalizer
  private let presentPaywall: () -> Void
  private let contentStack = NSStackView()
  private var cancellables: Set<AnyCancellable> = []
  private var rebuildState: TabRebuildState = .hiddenClean

  init(
    storeManager: StoreManager,
    localizer: AppLocalizer,
    presentPaywall: @escaping () -> Void
  ) {
    self.storeManager = storeManager
    self.localizer = localizer
    self.presentPaywall = presentPaywall
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func loadView() {
    let rootView = NSView()
    view = rootView

    contentStack.orientation = .vertical
    contentStack.alignment = .leading
    contentStack.spacing = 18
    contentStack.translatesAutoresizingMaskIntoConstraints = false

    let scrollView = AppKitUI.makeScrollableDocumentView(
      content: contentStack,
      maxContentWidth: 560,
      edgeInsets: NSEdgeInsets(top: 16, left: 16, bottom: 20, right: 16)
    )
    rootView.addSubview(scrollView)
    NSLayoutConstraint.activate([
      scrollView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
      scrollView.topAnchor.constraint(equalTo: rootView.topAnchor),
      scrollView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
    ])

    rebuildContent()
    observeChanges()
  }

  override func viewWillAppear() {
    super.viewWillAppear()
    if rebuildState.handleWillAppear() {
      rebuildContent()
    }
  }

  override func viewWillDisappear() {
    super.viewWillDisappear()
    rebuildState.handleWillDisappear()
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    Task { [weak self] in
      guard let self else { return }
      await self.storeManager.loadProducts()
      await self.storeManager.refreshEntitlements()
    }
  }

  private func observeChanges() {
    storeManager.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.requestRebuild()
      }
      .store(in: &cancellables)

    localizer.$language
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.requestRebuild()
      }
      .store(in: &cancellables)
  }

  private func requestRebuild() {
    guard rebuildState.markDirty() else {
      return
    }
    DispatchQueue.main.async { [weak self] in
      guard let self, self.rebuildState.consumeScheduledRebuild() else {
        return
      }
      self.rebuildContent()
    }
  }

  private func rebuildContent() {
    for subview in contentStack.arrangedSubviews {
      contentStack.removeArrangedSubview(subview)
      subview.removeFromSuperview()
    }

    let heroSection = GroupedFormSectionView(rows: [makeHeroRow()], rowVerticalInset: 14)
    addSection(heroSection)

    let badgeChip: StoreBadgeChipView
    if let badgeTitle = storeManager.badgeTitle(localizer: localizer) {
      badgeChip = StoreBadgeChipView(
        title: badgeTitle,
        prominence: storeManager.hasSupporterBadge ? .supporter : .lifetime
      )
    } else {
      badgeChip = StoreBadgeChipView(title: localized("Free"), prominence: .free)
    }

    let accessSection = GroupedFormSectionView(
      headerTitle: localized("Access"),
      rows: [
        AppKitUI.makeLabeledRow(title: localized("Current Plan"), control: badgeChip),
        AppKitUI.makeLabeledRow(
          title: localized("Lifetime Features"),
          control: AppKitUI.makeLabel(
            localized(storeManager.hasPaidAccess ? "Available" : "Not unlocked"),
            color: .secondaryLabelColor
          )
        ),
        AppKitUI.makeLabeledRow(
          title: localized("Supporter Badge"),
          control: AppKitUI.makeLabel(
            localized(storeManager.hasSupporterBadge ? "Active" : "Not active"),
            color: .secondaryLabelColor
          )
        ),
      ]
    )
    addSection(accessSection)

    if storeManager.hasLifetimeUnlock && !storeManager.hasSupporterBadge {
      let supporterDetail = AppKitUI.makeWrappingLabel(
        localized("Lifetime is already active. Supporter can still be purchased separately if you want the badge and an extra way to fund VivyShot development."),
        font: .systemFont(ofSize: 12.5),
        color: .secondaryLabelColor
      )
      let purchaseSupporterButton = ClosureButton(title: localized("Purchase Supporter Badge")) { [weak self] in
        self?.presentPaywall()
      }
      let supporterRow = NSStackView(views: [supporterDetail, purchaseSupporterButton])
      supporterRow.orientation = .vertical
      supporterRow.alignment = .leading
      supporterRow.spacing = 10
      supporterRow.translatesAutoresizingMaskIntoConstraints = false
      supporterDetail.widthAnchor.constraint(equalTo: supporterRow.widthAnchor).isActive = true

      let supporterSection = GroupedFormSectionView(
        headerTitle: localized("Supporter"),
        rows: [supporterRow]
      )
      addSection(supporterSection)
    }

    let primaryButton = ClosureButton(title: primaryActionTitle) { [weak self] in
      self?.presentPaywall()
    }
    let restoreButton = ClosureButton(title: localized("Restore Purchases")) { [weak self] in
      guard let self else { return }
      Task { await self.storeManager.restorePurchases() }
    }
    restoreButton.isEnabled = storeManager.restoreState != .restoring

    let actionsSection = GroupedFormSectionView(
      headerTitle: localized("Actions"),
      rows: [
        makeLeadingButtonRow(primaryButton),
        makeLeadingButtonRow(restoreButton),
      ]
    )
    addSection(actionsSection)
  }

  private func addSection(_ section: NSView) {
    contentStack.addArrangedSubview(section)
    section.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
  }

  private func makeLeadingButtonRow(_ button: NSButton) -> NSView {
    let row = NSStackView(views: [button, AppKitUI.makeSpacer()])
    row.orientation = .horizontal
    row.alignment = .centerY
    row.translatesAutoresizingMaskIntoConstraints = false
    return row
  }

  private func makeHeroRow() -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 14
    row.translatesAutoresizingMaskIntoConstraints = false

    let badgeView = GradientBadgeIconView(
      symbolName: storeManager.hasPaidAccess ? "checkmark.seal.fill" : "sparkles",
      colors: headerGradientColors
    )
    NSLayoutConstraint.activate([
      badgeView.widthAnchor.constraint(equalToConstant: 48),
      badgeView.heightAnchor.constraint(equalToConstant: 48),
    ])

    let textStack = NSStackView()
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 4
    textStack.translatesAutoresizingMaskIntoConstraints = false

    textStack.addArrangedSubview(
      AppKitUI.makeLabel(localized("VivyShot Access"), font: .systemFont(ofSize: 13.5, weight: .semibold))
    )
    textStack.addArrangedSubview(
      AppKitUI.makeWrappingLabel(storeHeadline, font: .systemFont(ofSize: 12), color: .secondaryLabelColor)
    )
    if let badgeTitle = storeManager.badgeTitle(localizer: localizer) {
      textStack.addArrangedSubview(
        AppKitUI.makeLabel(
          String(format: localized("%@ is active on this Mac."), badgeTitle),
          font: .systemFont(ofSize: 11),
          color: .secondaryLabelColor
        )
      )
    }

    row.addArrangedSubview(badgeView)
    row.addArrangedSubview(textStack)
    row.addArrangedSubview(AppKitUI.makeSpacer())

    if let badgeTitle = storeManager.badgeTitle(localizer: localizer) {
      row.addArrangedSubview(
        StoreBadgeChipView(
          title: badgeTitle,
          prominence: storeManager.hasSupporterBadge ? .supporter : .lifetime
        )
      )
    } else {
      let button = ClosureButton(title: localized("Purchase License")) { [weak self] in
        self?.presentPaywall()
      }
      button.bezelColor = .controlAccentColor
      row.addArrangedSubview(button)
    }

    return row
  }

  private var primaryActionTitle: String {
    if storeManager.hasSupporterBadge {
      return localized("License Details")
    }
    if storeManager.hasLifetimeUnlock {
      return localized("License Options")
    }
    return localized("Purchase License")
  }

  private var storeHeadline: String {
    if storeManager.hasSupporterBadge {
      return localized("Thanks for supporting VivyShot.")
    }
    if storeManager.hasLifetimeUnlock {
      return localized("Lifetime access is unlocked.")
    }
    return localized("Free forever for the core workflow.")
  }

  private var headerGradientColors: [NSColor] {
    if storeManager.hasSupporterBadge {
      return [NSColor.systemOrange, NSColor(calibratedRed: 0.78, green: 0.42, blue: 0.18, alpha: 1)]
    }
    if storeManager.hasLifetimeUnlock {
      return [NSColor.controlAccentColor, NSColor(calibratedRed: 0.18, green: 0.45, blue: 0.96, alpha: 1)]
    }
    return [NSColor.controlAccentColor, NSColor(calibratedRed: 0.26, green: 0.54, blue: 0.98, alpha: 1)]
  }

  private func localized(_ value: String.LocalizationValue) -> String {
    localizer.string(value)
  }

  private func localized(_ value: String) -> String {
    localizer.string(value)
  }
}

private final class GradientBadgeIconView: NSView {
  private let gradientLayer = CAGradientLayer()
  private let colors: [NSColor]

  init(symbolName: String, colors: [NSColor]) {
    self.colors = colors
    super.init(frame: CGRect(x: 0, y: 0, width: 48, height: 48))
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.cornerRadius = 14
    layer?.cornerCurve = .continuous
    layer?.masksToBounds = true

    gradientLayer.startPoint = CGPoint(x: 0, y: 1)
    gradientLayer.endPoint = CGPoint(x: 1, y: 0)
    layer?.addSublayer(gradientLayer)

    let icon = AppKitUI.makeSymbolImageView(symbolName, pointSize: 20, weight: .semibold, tintColor: .white)
    addSubview(icon)
    NSLayoutConstraint.activate([
      icon.centerXAnchor.constraint(equalTo: centerXAnchor),
      icon.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    applyColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func layout() {
    super.layout()
    gradientLayer.frame = bounds
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyColors()
  }

  private func applyColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      gradientLayer.colors = colors.map(\.cgColor)
    }
  }
}
