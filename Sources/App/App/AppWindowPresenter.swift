import AppKit
import Darwin

/// Explicit lifecycle state machine for lazily-created app windows released on close.
@MainActor
private enum ManagedWindowSlot<Controller: NSWindowController> {
  case closed
  case open(Controller)

  mutating func openOrReuse(make: () -> Controller) -> Controller {
    switch self {
    case .open(let existing):
      return existing
    case .closed:
      let created = make()
      self = .open(created)
      return created
    }
  }

  func closeIfOpen() {
    if case .open(let controller) = self {
      controller.close()
    }
  }

  /// Transitions `.open` -> `.closed` and extends the controller's lifetime across the current
  /// AppKit `windowWillClose` call stack before releasing it and trimming malloc pages.
  mutating func transitionToClosed(matching closingController: Controller? = nil) {
    guard case .open(let active) = self else {
      return
    }
    if let closingController, active !== closingController {
      return
    }
    self = .closed
    DispatchQueue.main.async {
      withExtendedLifetime(active) {}
      _ = malloc_zone_pressure_relief(nil, 0)
    }
  }
}

/// Owns app-level windows that are reachable from multiple features, creating them lazily and releasing them on close.
@MainActor
final class AppWindowPresenter {
  private let settings: AppSettings
  private let localizer: AppLocalizer
  private let storeManager: StoreManager
  private let statisticsStore: StatisticsStore
  private let welcomeStateStore: WelcomeStateStore
  private let launchAtLoginController: LaunchAtLoginController
  private let toastPresenter: ToastPresenting

  private var paywallSlot: ManagedWindowSlot<PaywallWindowController> = .closed
  private var welcomeSlot: ManagedWindowSlot<WelcomeWindowController> = .closed
  private var statisticsSlot: ManagedWindowSlot<StatisticsWindowController> = .closed
  private var settingsSlot: ManagedWindowSlot<SettingsWindowController> = .closed
  private var lastSelectedSettingsTabIndex = 0
  private lazy var captureTransitionPreviewCoordinator = CaptureTransitionPreviewCoordinator(
    settings: settings,
    storeManager: storeManager,
    statisticsStore: statisticsStore,
    toastPresenter: toastPresenter
  )
  private let recordingOverlaySettingsPreviewCoordinator = RecordingOverlaySettingsPreviewCoordinator()

  init(
    settings: AppSettings,
    localizer: AppLocalizer,
    storeManager: StoreManager,
    statisticsStore: StatisticsStore,
    welcomeStateStore: WelcomeStateStore,
    launchAtLoginController: LaunchAtLoginController,
    toastPresenter: ToastPresenting
  ) {
    self.settings = settings
    self.localizer = localizer
    self.storeManager = storeManager
    self.statisticsStore = statisticsStore
    self.welcomeStateStore = welcomeStateStore
    self.launchAtLoginController = launchAtLoginController
    self.toastPresenter = toastPresenter
  }

  var settingsPreviewActions: SettingsPreviewActions {
    SettingsPreviewActions(
      previewCaptureTransition: { [weak self] in
        self?.captureTransitionPreviewCoordinator.preview()
      },
      showRecordingOverlayPreview: { [weak self] kind, settings, onClose in
        self?.recordingOverlaySettingsPreviewCoordinator.show(kind, settings: settings, onClose: onClose)
      },
      closeRecordingOverlayPreview: { [weak self] kind in
        self?.recordingOverlaySettingsPreviewCoordinator.close(kind)
      },
      closeAllRecordingOverlayPreviews: { [weak self] in
        self?.recordingOverlaySettingsPreviewCoordinator.closeAll()
      }
    )
  }

  func presentPaywall() {
    let controller = paywallSlot.openOrReuse { makePaywallWindowController() }
    controller.show()
  }

  func dismissPaywall() {
    paywallSlot.closeIfOpen()
  }

  func presentSettings() {
    let controller = settingsSlot.openOrReuse { makeSettingsWindowController() }
    controller.show()
  }

  func presentWelcome(
    onStartCapture: @escaping () -> Void = {}
  ) {
    let controller = welcomeSlot.openOrReuse { makeWelcomeWindowController() }
    controller.show(
      onStartCapture: onStartCapture,
      onOpenSettings: { [weak self] in
        self?.presentSettings()
      }
    )
  }

  func presentWelcomeIfNeeded(
    onStartCapture: @escaping () -> Void = {}
  ) {
    guard !welcomeStateStore.hasSeenWelcome else {
      return
    }
    presentWelcome(onStartCapture: onStartCapture)
  }

  func presentStatistics() {
    let controller = statisticsSlot.openOrReuse { makeStatisticsWindowController() }
    controller.show()
  }

  private func makePaywallWindowController() -> PaywallWindowController {
    PaywallWindowController(
      localizer: localizer,
      storeManager: storeManager,
      onClose: { [weak self] in
        self?.paywallSlot.transitionToClosed()
      }
    )
  }

  private func makeWelcomeWindowController() -> WelcomeWindowController {
    WelcomeWindowController(
      settings: settings,
      localizer: localizer,
      welcomeStateStore: welcomeStateStore,
      onClose: { [weak self] in
        self?.welcomeSlot.transitionToClosed()
      }
    )
  }

  private func makeStatisticsWindowController() -> StatisticsWindowController {
    StatisticsWindowController(
      localizer: localizer,
      storeManager: storeManager,
      statisticsStore: statisticsStore,
      presentPaywall: { [weak self] in
        self?.presentPaywall()
      },
      onClose: { [weak self] in
        self?.statisticsSlot.transitionToClosed()
      }
    )
  }

  private func makeSettingsWindowController() -> SettingsWindowController {
    SettingsWindowController(
      settings: settings,
      localizer: localizer,
      storeManager: storeManager,
      statisticsStore: statisticsStore,
      launchAtLoginController: launchAtLoginController,
      initialSelectedTabIndex: lastSelectedSettingsTabIndex,
      presentPaywall: { [weak self] in
        self?.presentPaywall()
      },
      previewActions: settingsPreviewActions,
      onClose: { [weak self] selectedTabIndex in
        self?.lastSelectedSettingsTabIndex = selectedTabIndex
        self?.settingsSlot.transitionToClosed()
      }
    )
  }
}
