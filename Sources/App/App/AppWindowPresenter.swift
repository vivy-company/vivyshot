import AppKit
import Darwin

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

  private var paywallWindowController: PaywallWindowController?
  private var welcomeWindowController: WelcomeWindowController?
  private var statisticsWindowController: StatisticsWindowController?
  private var settingsWindowController: SettingsWindowController?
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
    let controller = paywallWindowController ?? makePaywallWindowController()
    paywallWindowController = controller
    controller.show()
  }

  func dismissPaywall() {
    paywallWindowController?.close()
  }

  func presentSettings() {
    let controller = settingsWindowController ?? makeSettingsWindowController()
    settingsWindowController = controller
    controller.show()
  }

  func presentWelcome(
    onStartCapture: @escaping () -> Void = {}
  ) {
    let controller = welcomeWindowController ?? makeWelcomeWindowController()
    welcomeWindowController = controller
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
    let controller = statisticsWindowController ?? makeStatisticsWindowController()
    statisticsWindowController = controller
    controller.show()
  }

  private func makePaywallWindowController() -> PaywallWindowController {
    PaywallWindowController(
      localizer: localizer,
      storeManager: storeManager,
      onClose: { [weak self] in
        self?.paywallWindowController = nil
        self?.scheduleMemoryPressureRelief()
      }
    )
  }

  private func makeWelcomeWindowController() -> WelcomeWindowController {
    WelcomeWindowController(
      settings: settings,
      localizer: localizer,
      welcomeStateStore: welcomeStateStore,
      onClose: { [weak self] in
        self?.welcomeWindowController = nil
        self?.scheduleMemoryPressureRelief()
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
        self?.statisticsWindowController = nil
        self?.scheduleMemoryPressureRelief()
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
        self?.settingsWindowController = nil
        self?.scheduleMemoryPressureRelief()
      }
    )
  }

  private func scheduleMemoryPressureRelief() {
    DispatchQueue.main.async {
      _ = malloc_zone_pressure_relief(nil, 0)
    }
  }
}
