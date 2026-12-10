import AppKit
import Combine

@MainActor
final class WelcomeWindowController: NSWindowController, NSWindowDelegate {
  private let settings: AppSettings
  private let localizer: AppLocalizer
  private let welcomeStateStore: WelcomeStateStore
  private let onClose: (() -> Void)?
  private var dockPresenceReason: AppDockPresenceReason {
    .welcome(ObjectIdentifier(self))
  }

  init(
    settings: AppSettings,
    localizer: AppLocalizer,
    welcomeStateStore: WelcomeStateStore,
    onClose: (() -> Void)? = nil
  ) {
    self.settings = settings
    self.localizer = localizer
    self.welcomeStateStore = welcomeStateStore
    self.onClose = onClose
    let contentSize = Self.contentSize(needsScreenRecordingPermission: !ScreenRecordingPermission.isGranted)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: contentSize.width, height: contentSize.height),
      styleMask: [.titled, .closable, .fullSizeContentView],
      backing: .buffered,
      defer: true
    )
    window.title = String(localized: "Welcome to VivyShot", bundle: localizer.bundle)
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.toolbarStyle = .unified
    window.backgroundColor = .windowBackgroundColor
    window.isReleasedWhenClosed = false
    window.center()
    window.setContentSize(contentSize)
    window.contentMinSize = NSSize(width: 520, height: 560)

    super.init(window: window)
    window.delegate = self
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  func show(
    onStartCapture: @escaping () -> Void,
    onOpenSettings: @escaping () -> Void = {}
  ) {
    guard let window else { return }

    AppDockPresence.track(dockPresenceReason, window: window)
    let needsPermission = !ScreenRecordingPermission.isGranted
    let contentSize = Self.contentSize(needsScreenRecordingPermission: needsPermission)
    window.title = String(localized: "Welcome to VivyShot", bundle: localizer.bundle)
    window.setContentSize(contentSize)
    let controller = WelcomeViewController(
      localizer: localizer,
      settings: settings,
      screenRecordingAllowed: !needsPermission,
      onStartCapture: { [weak self] in
        self?.completeWelcome()
        onStartCapture()
      },
      onOpenSettings: { [weak self] in
        self?.completeWelcome()
        onOpenSettings()
      },
      onOpenScreenRecordingSettings: {
        ScreenRecordingPermission.openSystemSettings()
      }
    )
    window.contentViewController = controller
    window.setContentSize(contentSize)
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  func windowWillClose(_ notification: Notification) {
    welcomeStateStore.markSeen()
    window?.contentViewController = nil
    AppDockPresence.release(dockPresenceReason)
    onClose?()
  }

  private func completeWelcome() {
    welcomeStateStore.markSeen()
    window?.close()
  }

  private static func contentSize(needsScreenRecordingPermission: Bool) -> NSSize {
    NSSize(width: 560, height: needsScreenRecordingPermission ? 700 : 640)
  }
}

@MainActor
private final class WelcomeViewController: NSViewController {
  private let localizer: AppLocalizer
  private let settings: AppSettings
  private var screenRecordingAllowed: Bool
  private var screenRecordingRequestInProgress = false
  private var screenRecordingRequestCompleted = false
  private let onStartCapture: () -> Void
  private let onOpenSettings: () -> Void
  private let onOpenScreenRecordingSettings: () -> Void

  private let rootStack = NSStackView()
  private var cancellables: Set<AnyCancellable> = []

  init(
    localizer: AppLocalizer,
    settings: AppSettings,
    screenRecordingAllowed: Bool,
    onStartCapture: @escaping () -> Void,
    onOpenSettings: @escaping () -> Void,
    onOpenScreenRecordingSettings: @escaping () -> Void
  ) {
    self.localizer = localizer
    self.settings = settings
    self.screenRecordingAllowed = screenRecordingAllowed
    self.onStartCapture = onStartCapture
    self.onOpenSettings = onOpenSettings
    self.onOpenScreenRecordingSettings = onOpenScreenRecordingSettings
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func loadView() {
    let rootView = NSView()
    rootView.wantsLayer = true
    view = rootView

    rootStack.orientation = .vertical
    rootStack.alignment = .centerX
    rootStack.spacing = 24
    rootStack.translatesAutoresizingMaskIntoConstraints = false
    rootView.addSubview(rootStack)

    NSLayoutConstraint.activate([
      rootStack.leadingAnchor.constraint(equalTo: rootView.leadingAnchor, constant: 40),
      rootStack.trailingAnchor.constraint(equalTo: rootView.trailingAnchor, constant: -40),
      rootStack.topAnchor.constraint(equalTo: rootView.topAnchor, constant: 42),
      rootStack.bottomAnchor.constraint(equalTo: rootView.bottomAnchor, constant: -40),
    ])

    rebuildContent()
    observeChanges()
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    let allowed = ScreenRecordingPermission.isGranted
    if allowed != screenRecordingAllowed {
      screenRecordingAllowed = allowed
      rebuildContent()
    }
  }

  private func observeChanges() {
    localizer.$language
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.rebuildContent()
      }
      .store(in: &cancellables)

    settings.captureShortcutChanges
      .receive(on: RunLoop.main)
      .sink { [weak self] in
        self?.rebuildContent()
      }
      .store(in: &cancellables)
  }

  private func rebuildContent() {
    for subview in rootStack.arrangedSubviews {
      rootStack.removeArrangedSubview(subview)
      subview.removeFromSuperview()
    }

    let header = makeHeader()
    let featureList = makeFeatureList()
    let shortcutHero = makeShortcutHero()

    rootStack.addArrangedSubview(header)
    header.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

    rootStack.addArrangedSubview(featureList)
    featureList.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

    rootStack.addArrangedSubview(shortcutHero)
    shortcutHero.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

    if !screenRecordingAllowed {
      let permissionCard = makePermissionRow()
      rootStack.addArrangedSubview(permissionCard)
      permissionCard.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
    }

    let spacer = AppKitUI.makeSpacer(orientation: .vertical)
    spacer.heightAnchor.constraint(greaterThanOrEqualToConstant: 8).isActive = true
    rootStack.addArrangedSubview(spacer)

    let actions = makeActionRow()
    rootStack.addArrangedSubview(actions)
    actions.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
  }

  private func makeHeader() -> NSView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 14
    stack.translatesAutoresizingMaskIntoConstraints = false

    let iconContainer = NSView()
    iconContainer.wantsLayer = true
    iconContainer.layer?.shadowColor = NSColor.black.cgColor
    iconContainer.layer?.shadowOpacity = 0.14
    iconContainer.layer?.shadowRadius = 10
    iconContainer.layer?.shadowOffset = CGSize(width: 0, height: -5)
    iconContainer.translatesAutoresizingMaskIntoConstraints = false

    let iconView = NSImageView(image: NSApp.applicationIconImage)
    iconView.imageScaling = .scaleProportionallyUpOrDown
    iconView.wantsLayer = true
    iconView.layer?.cornerRadius = 18
    iconView.layer?.cornerCurve = .continuous
    iconView.layer?.masksToBounds = true
    iconView.translatesAutoresizingMaskIntoConstraints = false
    iconContainer.addSubview(iconView)

    NSLayoutConstraint.activate([
      iconContainer.widthAnchor.constraint(equalToConstant: 80),
      iconContainer.heightAnchor.constraint(equalToConstant: 80),
      iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor),
      iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor),
      iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor),
      iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor),
    ])

    let titleFont: NSFont = {
      let descriptor = NSFont.systemFont(ofSize: 26, weight: .bold).fontDescriptor.withDesign(.rounded)
      return descriptor.flatMap { NSFont(descriptor: $0, size: 26) } ?? .systemFont(ofSize: 26, weight: .bold)
    }()
    let titleLabel = AppKitUI.makeLabel(
      localized("Welcome to VivyShot"),
      font: titleFont,
      color: .labelColor,
      alignment: .center
    )
    let subtitleLabel = AppKitUI.makeWrappingLabel(
      localized("Capture screenshots and recordings from the menu bar or with one shortcut."),
      font: .systemFont(ofSize: 13),
      color: .secondaryLabelColor,
      alignment: .center
    )

    let textStack = NSStackView(views: [titleLabel, subtitleLabel])
    textStack.orientation = .vertical
    textStack.alignment = .centerX
    textStack.spacing = 6
    textStack.translatesAutoresizingMaskIntoConstraints = false

    stack.addArrangedSubview(iconContainer)
    stack.addArrangedSubview(textStack)
    subtitleLabel.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    return stack
  }

  private func makeFeatureList() -> NSView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 16
    stack.translatesAutoresizingMaskIntoConstraints = false

    let rows = [
      makeFeatureRow(
        systemImage: "camera.viewfinder",
        title: localized("Capture"),
        detail: localized("Select a region, window, or screen.")
      ),
      makeFeatureRow(
        systemImage: "pencil.and.outline",
        title: localized("Edit"),
        detail: localized("Annotate screenshots or prepare recordings.")
      ),
      makeFeatureRow(
        systemImage: "square.and.arrow.up",
        title: localized("Share"),
        detail: localized("Copy, save, or export when you are done.")
      ),
    ]
    for row in rows {
      stack.addArrangedSubview(row)
      row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }
    return stack
  }

  private func makeFeatureRow(systemImage: String, title: String, detail: String) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 13
    row.translatesAutoresizingMaskIntoConstraints = false

    let icon = AppKitUI.makeSymbolImageView(systemImage, pointSize: 18, weight: .semibold, tintColor: .controlAccentColor)
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: 30),
      icon.heightAnchor.constraint(equalToConstant: 30),
    ])

    let titleLabel = AppKitUI.makeLabel(title, font: .systemFont(ofSize: 13, weight: .semibold), color: .labelColor)
    let detailLabel = AppKitUI.makeWrappingLabel(detail, font: .systemFont(ofSize: 12), color: .secondaryLabelColor)

    let textStack = NSStackView(views: [titleLabel, detailLabel])
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 2
    textStack.translatesAutoresizingMaskIntoConstraints = false

    row.addArrangedSubview(icon)
    row.addArrangedSubview(textStack)
    return row
  }

  private func makeShortcutHero() -> NSView {
    let card = AppKitCardView(
      cornerRadius: 16,
      borderWidth: 0.5,
      fillColor: { NSColor.quaternarySystemFill },
      borderColor: { NSColor.separatorColor }
    )
    card.translatesAutoresizingMaskIntoConstraints = false

    let shortcutLabel = AppKitUI.makeLabel(
      settings.captureShortcutDisplay,
      font: .monospacedSystemFont(ofSize: 38, weight: .semibold),
      color: .labelColor,
      alignment: .center
    )
    shortcutLabel.setAccessibilityLabel(localized("Capture Shortcut"))

    let captionLabel = AppKitUI.makeLabel(
      localized("Press anywhere to capture a region."),
      font: .systemFont(ofSize: 13, weight: .medium),
      color: .secondaryLabelColor,
      alignment: .center
    )

    let stack = NSStackView(views: [shortcutLabel, captionLabel])
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 10
    stack.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(stack)

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 24),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24),
    ])

    return card
  }

  private func makePermissionRow() -> NSView {
    let card = AppKitCardView(
      cornerRadius: 12,
      borderWidth: 1,
      fillColor: { NSColor.systemOrange.withAlphaComponent(0.09) },
      borderColor: { NSColor.systemOrange.withAlphaComponent(0.22) }
    )
    card.translatesAutoresizingMaskIntoConstraints = false

    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 12
    row.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(row)

    let icon = AppKitUI.makeSymbolImageView(
      "exclamationmark.triangle.fill",
      pointSize: 18,
      weight: .semibold,
      tintColor: .systemOrange
    )
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: 30),
      icon.heightAnchor.constraint(equalToConstant: 30),
    ])

    let titleLabel = AppKitUI.makeLabel(
      localized("Screen Recording Permission"),
      font: .systemFont(ofSize: 13, weight: .semibold),
      color: .labelColor
    )
    let detailLabel = AppKitUI.makeWrappingLabel(
      localized("Needed before VivyShot can capture your screen."),
      font: .systemFont(ofSize: 11.5),
      color: .secondaryLabelColor
    )
    let textStack = NSStackView(views: [titleLabel, detailLabel])
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 3
    textStack.translatesAutoresizingMaskIntoConstraints = false

    let buttonStack = NSStackView()
    buttonStack.orientation = .vertical
    buttonStack.alignment = .trailing
    buttonStack.spacing = 6
    buttonStack.translatesAutoresizingMaskIntoConstraints = false

    let continueButton = ClosureButton(
      title: screenRecordingRequestInProgress ? localized("Checking…") : localized("Continue")
    ) { [weak self] in
      guard let self else { return }
      self.screenRecordingRequestInProgress = true
      self.rebuildContent()
      let allowed = ScreenRecordingPermission.requestAccess()
      self.screenRecordingAllowed = allowed
      self.screenRecordingRequestInProgress = false
      self.screenRecordingRequestCompleted = !allowed
      self.rebuildContent()
    }
    continueButton.bezelColor = .controlAccentColor
    continueButton.controlSize = .regular
    continueButton.isEnabled = !screenRecordingRequestInProgress
    buttonStack.addArrangedSubview(continueButton)

    if screenRecordingRequestCompleted {
      let openSystemButton = ClosureButton(title: localized("Open System Settings")) { [weak self] in
        guard let self else { return }
        self.screenRecordingAllowed = ScreenRecordingPermission.isGranted
        if !self.screenRecordingAllowed {
          self.onOpenScreenRecordingSettings()
        } else {
          self.rebuildContent()
        }
      }
      openSystemButton.controlSize = .small
      buttonStack.addArrangedSubview(openSystemButton)
    }

    row.addArrangedSubview(icon)
    row.addArrangedSubview(textStack)
    row.addArrangedSubview(AppKitUI.makeSpacer())
    row.addArrangedSubview(buttonStack)

    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
      row.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
      row.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
      row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
    ])

    return card
  }

  private func makeActionRow() -> NSView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 10
    stack.translatesAutoresizingMaskIntoConstraints = false

    let startButton = ClosureButton(title: localized("Start Capture")) { [weak self] in
      self?.onStartCapture()
    }
    startButton.bezelColor = .controlAccentColor
    startButton.controlSize = .large
    startButton.font = .systemFont(ofSize: 13, weight: .semibold)
    startButton.keyEquivalent = "\r"
    startButton.widthAnchor.constraint(equalToConstant: 280).isActive = true

    let settingsButton = ClosureButton(title: localized("Settings")) { [weak self] in
      self?.onOpenSettings()
    }
    settingsButton.controlSize = .large
    settingsButton.font = .systemFont(ofSize: 13, weight: .semibold)
    settingsButton.widthAnchor.constraint(equalToConstant: 280).isActive = true

    stack.addArrangedSubview(startButton)
    stack.addArrangedSubview(settingsButton)
    return stack
  }

  private func localized(_ key: String) -> String {
    localizer.string(key)
  }
}
