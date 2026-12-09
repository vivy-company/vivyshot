import AppKit

/// AppKit lifecycle delegate for menu-bar activation, main menu, UI-test presentation, and crash shutdown state.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  var environment: AppEnvironment?
  private var uiTestWindow: NSWindow?

  init(environment: AppEnvironment? = nil) {
    self.environment = environment
    super.init()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    configureMainMenu()

    if let environment {
      environment.statusController.installMenuBarItem(
        storeManager: environment.storeManager,
        localizer: environment.localizer,
        router: environment.router
      )
    }

    if UITestRuntime.isEnabled {
      NSApp.setActivationPolicy(.regular)
      NSApp.activate(ignoringOtherApps: true)
      DispatchQueue.main.async {
        self.presentUITestHarnessWindowIfNeeded()
      }
    } else {
      NSApp.setActivationPolicy(.accessory)
      DispatchQueue.main.async {
        self.environment?.crashReporter.presentRecoveredCrashNoticeIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
          self.environment?.router.presentWelcomeIfNeeded()
        }
      }
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    environment?.crashReporter.markCleanShutdown()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    AppDockPresence.frontTrackedWindows()
    return false
  }

  @objc
  private func openSettingsFromMainMenu(_ sender: Any?) {
    environment?.router.presentSettings()
  }

  private func configureMainMenu() {
    let mainMenu = NSMenu()

    let appMenuItem = NSMenuItem()
    let appMenu = NSMenu(title: "VivyShot")
    let settingsItem = NSMenuItem(
      title: AppLocalizer.shared.string("Settings…"),
      action: #selector(openSettingsFromMainMenu(_:)),
      keyEquivalent: ","
    )
    settingsItem.target = self
    appMenu.addItem(settingsItem)
    appMenu.addItem(.separator())
    appMenu.addItem(NSMenuItem(
      title: AppLocalizer.shared.string("Quit VivyShot"),
      action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q"
    ))
    appMenuItem.submenu = appMenu
    mainMenu.addItem(appMenuItem)

    let editMenuItem = NSMenuItem()
    let editMenu = NSMenu(title: "Edit")
    editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
    editMenu.addItem(NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"))
    editMenu.addItem(.separator())
    editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
    editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
    editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
    editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
    editMenuItem.submenu = editMenu
    mainMenu.addItem(editMenuItem)

    let windowMenuItem = NSMenuItem()
    let windowMenu = NSMenu(title: "Window")
    windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
    windowMenu.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
    windowMenuItem.submenu = windowMenu
    mainMenu.addItem(windowMenuItem)

    NSApp.mainMenu = mainMenu
  }

  private func presentUITestHarnessWindowIfNeeded() {
    guard let statusController = environment?.statusController else {
      return
    }

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 420, height: 220),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.center()
    window.title = "VivyShot UI Test Harness"
    window.isReleasedWhenClosed = false
    window.contentView = UITestHarnessView(statusController: statusController)
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    uiTestWindow = window
  }
}

enum AppDockPresenceReason: Hashable {
  case postRecordingReview(ObjectIdentifier)
  case postRecordingExportProgress(ObjectIdentifier)
  case settings
  case statistics(ObjectIdentifier)
  case paywall(ObjectIdentifier)
  case welcome(ObjectIdentifier)
}

@MainActor
enum AppDockPresence {
  private final class WeakWindow {
    weak var window: NSWindow?

    init(_ window: NSWindow) {
      self.window = window
    }
  }

  private static var trackedWindows: [AppDockPresenceReason: WeakWindow] = [:]
  private static var closeObservers: [AppDockPresenceReason: NSObjectProtocol] = [:]
  private static var pendingTokens: [AppDockPresenceReason: UUID] = [:]
  private static var activationReasons: Set<AppDockPresenceReason> = []

  static func acquire(_ reason: AppDockPresenceReason) {
    pendingTokens[reason] = nil
    activationReasons.insert(reason)
    applyActivationPolicy()
  }

  static func prepareForWindowPresentation(_ reason: AppDockPresenceReason, timeout: TimeInterval = 1.0) {
    let token = UUID()
    pendingTokens[reason] = token
    applyActivationPolicy()

    DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
      guard pendingTokens[reason] == token else {
        return
      }
      pendingTokens[reason] = nil
      applyActivationPolicy()
    }
  }

  static func track(_ reason: AppDockPresenceReason, window: NSWindow) {
    pendingTokens[reason] = nil
    activationReasons.insert(reason)
    trackedWindows[reason] = WeakWindow(window)
    observeClose(of: window, reason: reason)
    applyActivationPolicy()
  }

  static func release(_ reason: AppDockPresenceReason) {
    pendingTokens[reason] = nil
    activationReasons.remove(reason)
    trackedWindows[reason] = nil
    removeCloseObserver(for: reason)
    applyActivationPolicy()
  }

  @discardableResult
  static func frontTrackedWindows() -> Bool {
    pruneReleasedWindows()
    let windows = trackedWindows.values.compactMap(\.window)
    guard !windows.isEmpty else {
      applyActivationPolicy()
      return false
    }

    NSApp.setActivationPolicy(.regular)
    for window in windows {
      window.deminiaturize(nil)
      window.makeKeyAndOrderFront(nil)
    }
    NSApp.activate(ignoringOtherApps: true)
    return true
  }

  private static func observeClose(of window: NSWindow, reason: AppDockPresenceReason) {
    removeCloseObserver(for: reason)
    closeObservers[reason] = NotificationCenter.default.addObserver(
      forName: NSWindow.willCloseNotification,
      object: window,
      queue: .main
    ) { _ in
      Task { @MainActor in
        release(reason)
      }
    }
  }

  private static func removeCloseObserver(for reason: AppDockPresenceReason) {
    guard let observer = closeObservers.removeValue(forKey: reason) else {
      return
    }
    NotificationCenter.default.removeObserver(observer)
  }

  private static func pruneReleasedWindows() {
    let releasedReasons = trackedWindows.compactMap { reason, weakWindow in
      weakWindow.window == nil ? reason : nil
    }
    for reason in releasedReasons {
      trackedWindows[reason] = nil
      activationReasons.remove(reason)
      removeCloseObserver(for: reason)
    }
  }

  private static func applyActivationPolicy() {
    if UITestRuntime.isEnabled {
      NSApp.setActivationPolicy(.regular)
      return
    }

    pruneReleasedWindows()
    if trackedWindows.isEmpty && pendingTokens.isEmpty && activationReasons.isEmpty {
      NSApp.setActivationPolicy(.accessory)
    } else {
      NSApp.setActivationPolicy(.regular)
    }
  }
}
