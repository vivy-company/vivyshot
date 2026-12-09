import AppKit
import Combine

@MainActor
final class ReviewerModeSheetController: NSWindowController {
  init(storeManager: StoreManager, localizer: AppLocalizer = AppLocalizer.shared) {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 460, height: 320),
      styleMask: [.titled, .closable],
      backing: .buffered,
      defer: false
    )
    window.title = localizer.string("App Review")
    window.titleVisibility = .hidden
    window.isReleasedWhenClosed = false
    super.init(window: window)

    let viewController = ReviewerModeSheetViewController(
      storeManager: storeManager,
      localizer: localizer
    ) { [weak self] in
      self?.dismiss()
    }
    window.contentViewController = viewController
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  func presentSheet(for parent: NSWindow) {
    guard let window else { return }
    parent.beginSheet(window)
  }

  private func dismiss() {
    guard let window, let parent = window.sheetParent else {
      window?.close()
      return
    }
    parent.endSheet(window)
  }
}

@MainActor
private final class ReviewerModeSheetViewController: NSViewController, NSTextFieldDelegate {
  private let storeManager: StoreManager
  private let localizer: AppLocalizer
  private let onDismiss: () -> Void
  private var reviewCode = ""
  private var reviewError: String?

  private let rootStack = NSStackView()
  private var codeField: NSTextField?
  private var enableButton: NSButton?
  private var cancellables: Set<AnyCancellable> = []

  init(storeManager: StoreManager, localizer: AppLocalizer, onDismiss: @escaping () -> Void) {
    self.storeManager = storeManager
    self.localizer = localizer
    self.onDismiss = onDismiss
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func loadView() {
    let rootView = NSView(frame: NSRect(x: 0, y: 0, width: 460, height: 320))
    view = rootView

    rootStack.orientation = .vertical
    rootStack.alignment = .leading
    rootStack.spacing = 18
    rootStack.translatesAutoresizingMaskIntoConstraints = false
    rootView.addSubview(rootStack)

    NSLayoutConstraint.activate([
      rootView.widthAnchor.constraint(equalToConstant: 460),
      rootStack.leadingAnchor.constraint(equalTo: rootView.leadingAnchor, constant: 24),
      rootStack.trailingAnchor.constraint(equalTo: rootView.trailingAnchor, constant: -24),
      rootStack.topAnchor.constraint(equalTo: rootView.topAnchor, constant: 24),
      rootStack.bottomAnchor.constraint(equalTo: rootView.bottomAnchor, constant: -24),
    ])

    rebuildContent()

    storeManager.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.rebuildContent()
      }
      .store(in: &cancellables)
  }

  private func rebuildContent() {
    for subview in rootStack.arrangedSubviews {
      rootStack.removeArrangedSubview(subview)
      subview.removeFromSuperview()
    }
    codeField = nil
    enableButton = nil

    // Header
    let headerRow = NSStackView()
    headerRow.orientation = .horizontal
    headerRow.alignment = .centerY
    headerRow.spacing = 14
    headerRow.translatesAutoresizingMaskIntoConstraints = false

    let iconBg = AppKitCardView(
      cornerRadius: 22,
      borderWidth: 0,
      fillColor: { NSColor.systemGreen.withAlphaComponent(0.16) },
      borderColor: { .clear }
    )
    iconBg.translatesAutoresizingMaskIntoConstraints = false
    let icon = AppKitUI.makeSymbolImageView("checkmark.seal.fill", pointSize: 20, weight: .semibold, tintColor: .systemGreen)
    iconBg.addSubview(icon)
    NSLayoutConstraint.activate([
      iconBg.widthAnchor.constraint(equalToConstant: 44),
      iconBg.heightAnchor.constraint(equalToConstant: 44),
      icon.centerXAnchor.constraint(equalTo: iconBg.centerXAnchor),
      icon.centerYAnchor.constraint(equalTo: iconBg.centerYAnchor),
    ])

    let headerText = NSStackView(views: [
      AppKitUI.makeLabel(localized("App Review"), font: .systemFont(ofSize: 16, weight: .semibold)),
      AppKitUI.makeWrappingLabel(
        localized("Temporarily unlocks Lifetime and Supporter access."),
        font: .systemFont(ofSize: 11.5),
        color: .secondaryLabelColor
      ),
    ])
    headerText.orientation = .vertical
    headerText.alignment = .leading
    headerText.spacing = 4
    headerText.translatesAutoresizingMaskIntoConstraints = false

    headerRow.addArrangedSubview(iconBg)
    headerRow.addArrangedSubview(headerText)
    rootStack.addArrangedSubview(headerRow)
    headerRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

    // Status card
    let statusCard = makeStatusCard()
    rootStack.addArrangedSubview(statusCard)
    statusCard.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

    // Body section
    let bodyCard = storeManager.isReviewModeEnabled ? makeEnabledCard() : makeCodeCard()
    rootStack.addArrangedSubview(bodyCard)
    bodyCard.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

    // Done button
    let doneButton = ClosureButton(title: localized("Done")) { [weak self] in
      self?.onDismiss()
    }
    doneButton.keyEquivalent = "\r"
    let footerRow = NSStackView(views: [AppKitUI.makeSpacer(), doneButton])
    footerRow.orientation = .horizontal
    footerRow.alignment = .centerY
    footerRow.translatesAutoresizingMaskIntoConstraints = false
    rootStack.addArrangedSubview(footerRow)
    footerRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
  }

  private func makeStatusCard() -> NSView {
    let card = AppKitCardView(
      cornerRadius: 12,
      borderWidth: 0,
      fillColor: { NSColor.labelColor.withAlphaComponent(0.04) },
      borderColor: { .clear }
    )
    card.translatesAutoresizingMaskIntoConstraints = false

    let isEnabled = storeManager.isReviewModeEnabled
    let pill = AppKitCardView(
      cornerRadius: 10,
      borderWidth: 0,
      fillColor: { isEnabled ? NSColor.systemGreen.withAlphaComponent(0.18) : NSColor.secondaryLabelColor.withAlphaComponent(0.12) },
      borderColor: { .clear }
    )
    pill.translatesAutoresizingMaskIntoConstraints = false
    let pillLabel = AppKitUI.makeLabel(
      localized(isEnabled ? "Enabled" : "Disabled"),
      font: .systemFont(ofSize: 11, weight: .semibold),
      color: isEnabled ? .systemGreen : .secondaryLabelColor
    )
    pill.addSubview(pillLabel)
    NSLayoutConstraint.activate([
      pillLabel.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 10),
      pillLabel.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -10),
      pillLabel.topAnchor.constraint(equalTo: pill.topAnchor, constant: 4),
      pillLabel.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -4),
    ])

    let row = NSStackView(views: [
      AppKitUI.makeLabel(localized("Reviewer Mode"), font: .systemFont(ofSize: 12), color: .secondaryLabelColor),
      AppKitUI.makeSpacer(),
      pill,
    ])
    row.orientation = .horizontal
    row.alignment = .centerY
    row.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(row)

    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
      row.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
      row.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
      row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
    ])
    return card
  }

  private func makeEnabledCard() -> NSView {
    let card = AppKitCardView(
      cornerRadius: 12,
      borderWidth: 0,
      fillColor: { NSColor.labelColor.withAlphaComponent(0.04) },
      borderColor: { .clear }
    )
    card.translatesAutoresizingMaskIntoConstraints = false

    let disableButton = ClosureButton(title: localized("Disable Reviewer Mode")) { [weak self] in
      self?.storeManager.setReviewModeEnabled(false)
    }

    let stack = NSStackView(views: [
      AppKitUI.makeLabel(localized("Reviewer mode is active on this device."), font: .systemFont(ofSize: 12.5)),
      AppKitUI.makeWrappingLabel(reviewModeExpiryText, font: .systemFont(ofSize: 11.5), color: .secondaryLabelColor),
      disableButton,
    ])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(stack)

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
    ])
    return card
  }

  private func makeCodeCard() -> NSView {
    let card = AppKitCardView(
      cornerRadius: 12,
      borderWidth: 0,
      fillColor: { NSColor.labelColor.withAlphaComponent(0.04) },
      borderColor: { .clear }
    )
    card.translatesAutoresizingMaskIntoConstraints = false

    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(stack)

    let prompt = AppKitUI.makeWrappingLabel(
      localized("Enter the review code to enable full access for App Review."),
      font: .systemFont(ofSize: 12.5)
    )
    let field = NSTextField(string: reviewCode)
    field.placeholderString = localized("Review Code")
    field.bezelStyle = .roundedBezel
    field.delegate = self
    field.translatesAutoresizingMaskIntoConstraints = false
    codeField = field

    let button = ClosureButton(title: localized("Enable Reviewer Mode")) { [weak self] in
      guard let self else { return }
      let success = self.storeManager.enableReviewMode(code: self.reviewCode)
      if success {
        self.reviewError = nil
        self.reviewCode = ""
      } else {
        self.reviewError = self.localized("Invalid review code.")
      }
      self.rebuildContent()
    }
    button.bezelColor = .controlAccentColor
    button.isEnabled = !reviewCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    enableButton = button

    stack.addArrangedSubview(prompt)
    prompt.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    stack.addArrangedSubview(field)
    field.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    stack.addArrangedSubview(button)

    if let reviewError {
      let errLabel = AppKitUI.makeWrappingLabel(reviewError, font: .systemFont(ofSize: 11.5), color: .systemRed)
      stack.addArrangedSubview(errLabel)
      errLabel.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    let note = AppKitUI.makeWrappingLabel(
      localized("Reviewer mode is local-only and expires after 2 hours or when the app restarts."),
      font: .systemFont(ofSize: 11.5),
      color: .secondaryLabelColor
    )
    stack.addArrangedSubview(note)
    note.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
    ])
    return card
  }

  func controlTextDidChange(_ obj: Notification) {
    guard let field = obj.object as? NSTextField, field === codeField else { return }
    reviewCode = field.stringValue
    enableButton?.isEnabled = !reviewCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private var reviewModeExpiryText: String {
    guard let expiresAt = storeManager.reviewModeExpiresAt else {
      return String(
        localized: "Lifetime and Supporter access are unlocked until the app restarts.",
        bundle: localizer.bundle
      )
    }

    let format = String(
      localized: "Lifetime and Supporter access are unlocked until %@.",
      bundle: localizer.bundle
    )
    return String(format: format, expiresAt.formatted(date: .omitted, time: .shortened))
  }

  private func localized(_ value: String.LocalizationValue) -> String {
    localizer.string(value)
  }

  private func localized(_ value: String) -> String {
    localizer.string(value)
  }
}
