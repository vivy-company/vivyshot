import AppKit
import Combine

/// Menu-bar controller that connects the global shortcut, capture coordinator, and menu actions.
@MainActor
final class StatusItemController: NSObject, ObservableObject, NSMenuDelegate {
  private let settings: AppSettings
  private let captureCoordinator: CaptureCoordinating
  private let hotKeyManager = GlobalHotKeyManager()
  private var mainStatusItem: NSStatusItem?
  private var mainMenu: NSMenu?
  private var recordingStopStatusItem: NSStatusItem?
  private var settingsChangeCancellable: AnyCancellable?
  private var menuItemHandlers: [NSMenuItem: () -> Void] = [:]
  private weak var storeManager: StoreManager?
  private weak var localizer: AppLocalizer?
  private weak var router: AppRouter?
  private var isMenuBarInstalled = false
  @Published private(set) var isRecordingActive = false

  init(
    settings: AppSettings,
    captureCoordinator: CaptureCoordinating
  ) {
    self.settings = settings
    self.captureCoordinator = captureCoordinator
    super.init()
    configureHotKey()
    observeSettingsChanges()
    observeRecordingState()
  }

  func installMenuBarItem(
    storeManager: StoreManager,
    localizer: AppLocalizer,
    router: AppRouter
  ) {
    self.storeManager = storeManager
    self.localizer = localizer
    self.router = router
    isMenuBarInstalled = true
    updateStatusItems()
  }

  private func configureHotKey() {
    hotKeyManager.onTrigger = { [weak self] in
      guard let self else { return }
      if self.captureCoordinator.isVideoRecordingActive {
        self.captureCoordinator.stopActiveRecordingFromStatusItem()
      } else {
        self.captureCoordinator.startRegionCapture()
      }
    }

    applyHotKeyFromSettings()
  }

  private func observeSettingsChanges() {
    settingsChangeCancellable = settings.captureShortcutChanges
      .sink { [weak self] in
        self?.applyHotKeyFromSettings()
      }
  }

  private func observeRecordingState() {
    captureCoordinator.recordingStateObserver = self
  }

  private func applyHotKeyFromSettings() {
    let registered = hotKeyManager.registerHotKey(
      keyCode: settings.captureKeyCode,
      modifiers: settings.captureModifierFlags
    )
    if registered {
      return
    }

    NSLog("[VivyShot] Failed to register configured capture shortcut. Falling back to default.")
    let fallbackRegistered = hotKeyManager.registerDefaultHotKey()
    if fallbackRegistered {
      settings.resetCaptureShortcut()
    }
  }

  func captureOrStopPressed() {
    if captureCoordinator.isVideoRecordingActive {
      captureCoordinator.stopActiveRecordingFromStatusItem()
    } else {
      captureCoordinator.startRegionCapture()
    }
  }

  func startCapturePressed() {
    guard !captureCoordinator.isVideoRecordingActive else {
      return
    }
    captureCoordinator.startRegionCapture()
  }

  func quitPressed() {
    NSApplication.shared.terminate(nil)
  }

  private func updateStatusItems() {
    if isRecordingActive {
      removeMainStatusItem()
      installRecordingStopStatusItemIfNeeded()
    } else {
      removeRecordingStopStatusItem()
      if isMenuBarInstalled {
        installMainStatusItemIfNeeded()
      }
    }
  }

  private func installMainStatusItemIfNeeded() {
    guard mainStatusItem == nil else {
      return
    }

    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "VivyShot")
    statusItem.button?.imagePosition = .imageOnly
    statusItem.button?.toolTip = "VivyShot"

    let menu = NSMenu(title: "VivyShot")
    menu.autoenablesItems = false
    menu.delegate = self
    statusItem.menu = menu

    mainStatusItem = statusItem
    mainMenu = menu
    rebuildMainMenu(menu)
  }

  private func removeMainStatusItem() {
    guard let mainStatusItem else {
      return
    }
    NSStatusBar.system.removeStatusItem(mainStatusItem)
    self.mainStatusItem = nil
    self.mainMenu = nil
  }

  private func installRecordingStopStatusItemIfNeeded() {
    guard recordingStopStatusItem == nil else {
      return
    }

    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    recordingStopStatusItem = statusItem
    statusItem.button?.target = self
    statusItem.button?.action = #selector(recordingStopStatusItemPressed)
    statusItem.button?.sendAction(on: [.leftMouseUp])
    statusItem.button?.image = NSImage(systemSymbolName: "stop.circle.fill", accessibilityDescription: "Stop Recording")
    statusItem.button?.imagePosition = .imageOnly
    statusItem.button?.toolTip = "Stop Recording"
  }

  private func removeRecordingStopStatusItem() {
    guard let recordingStopStatusItem else {
      return
    }
    NSStatusBar.system.removeStatusItem(recordingStopStatusItem)
    self.recordingStopStatusItem = nil
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    guard menu === mainMenu else { return }
    rebuildMainMenu(menu)
  }

  private func rebuildMainMenu(_ menu: NSMenu) {
    menu.removeAllItems()
    menuItemHandlers.removeAll()

    let localizer = self.localizer ?? AppLocalizer.shared

    if isRecordingActive {
      addMenuItem(
        to: menu,
        title: localizer.string("Stop Recording"),
        symbol: "stop.circle",
        keyEquivalent: "s",
        modifiers: [.command]
      ) { [weak self] in
        self?.router?.captureOrStop()
      }
    } else {
      addMenuItem(
        to: menu,
        title: localizer.string("Capture Region"),
        symbol: "camera.viewfinder",
        keyEquivalent: "c",
        modifiers: [.command]
      ) { [weak self] in
        self?.router?.captureOrStop()
      }
    }

    menu.addItem(.separator())

    if let storeManager, storeManager.hasPaidAccess {
      let planTitle = String(
        format: localizer.string("Plan: %@"),
        storeManager.badgeTitle ?? storeManager.tierTitle
      )
      addMenuItem(
        to: menu,
        title: planTitle,
        symbol: storeManager.hasSupporterBadge ? "heart.circle.fill" : "checkmark.seal.fill"
      ) { [weak self] in
        self?.router?.presentPaywall()
      }
    } else {
      addMenuItem(
        to: menu,
        title: localizer.string("Purchase License"),
        symbol: "sparkles"
      ) { [weak self] in
        self?.router?.presentPaywall()
      }
    }

    menu.addItem(.separator())

    addMenuItem(
      to: menu,
      title: localizer.string("Getting Started…"),
      symbol: "questionmark.circle"
    ) { [weak self] in
      self?.router?.presentWelcome()
    }

    addMenuItem(
      to: menu,
      title: localizer.string("Statistics…"),
      symbol: "chart.bar.xaxis"
    ) { [weak self] in
      self?.router?.presentStatistics()
    }

    addMenuItem(
      to: menu,
      title: localizer.string("Settings…"),
      symbol: "gearshape",
      keyEquivalent: ",",
      modifiers: [.command]
    ) { [weak self] in
      self?.router?.presentSettings()
    }

    menu.addItem(.separator())

    addMenuItem(
      to: menu,
      title: localizer.string("Quit VivyShot"),
      symbol: "power",
      keyEquivalent: "q",
      modifiers: [.command]
    ) { [weak self] in
      self?.router?.quit()
    }
  }

  private func addMenuItem(
    to menu: NSMenu,
    title: String,
    symbol: String,
    keyEquivalent: String = "",
    modifiers: NSEvent.ModifierFlags = [],
    action: @escaping () -> Void
  ) {
    let item = NSMenuItem(title: title, action: #selector(menuActionTriggered(_:)), keyEquivalent: keyEquivalent)
    item.target = self
    item.keyEquivalentModifierMask = modifiers
    item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
    menuItemHandlers[item] = action
    menu.addItem(item)
  }

  @objc
  private func menuActionTriggered(_ sender: NSMenuItem) {
    menuItemHandlers[sender]?()
  }

  @objc
  private func recordingStopStatusItemPressed() {
    captureCoordinator.stopActiveRecordingFromStatusItem()
  }
}

extension StatusItemController: RecordingStateObserving {
  func recordingStateDidChange(isRecording: Bool) {
    isRecordingActive = isRecording
    updateStatusItems()
  }
}
