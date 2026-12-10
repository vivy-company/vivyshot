import AppKit
import Combine

/// Pure AppKit Settings window backed by a toolbar-style NSTabViewController.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
  private let settings: AppSettings
  private let localizer: AppLocalizer
  private let storeManager: StoreManager
  private let statisticsStore: StatisticsStore
  private let launchAtLoginController: LaunchAtLoginController
  private let presentPaywall: () -> Void
  private let previewActions: SettingsPreviewActions
  private let initialSelectedTabIndex: Int
  private let onClose: ((Int) -> Void)?

  private let tabViewController = SettingsTabViewController()
  private var videoTabController: SettingsVideoTabViewController?
  private var reviewerModeSheetController: ReviewerModeSheetController?
  private var languageCancellable: AnyCancellable?

  private struct TabDefinition {
    let identifier: String
    let titleKey: String
    let symbolName: String
    let viewController: NSViewController
  }

  private var tabDefinitions: [TabDefinition] = []

  init(
    settings: AppSettings,
    localizer: AppLocalizer,
    storeManager: StoreManager,
    statisticsStore: StatisticsStore,
    launchAtLoginController: LaunchAtLoginController,
    initialSelectedTabIndex: Int = 0,
    presentPaywall: @escaping () -> Void,
    previewActions: SettingsPreviewActions,
    onClose: ((Int) -> Void)? = nil
  ) {
    self.settings = settings
    self.localizer = localizer
    self.storeManager = storeManager
    self.statisticsStore = statisticsStore
    self.launchAtLoginController = launchAtLoginController
    self.initialSelectedTabIndex = initialSelectedTabIndex
    self.presentPaywall = presentPaywall
    self.previewActions = previewActions
    self.onClose = onClose

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 640),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: true
    )
    window.title = localizer.string("Settings")
    window.toolbarStyle = .preference
    window.backgroundColor = .windowBackgroundColor
    window.isReleasedWhenClosed = false
    window.contentMinSize = NSSize(width: 520, height: 620)
    window.setContentSize(NSSize(width: 600, height: 640))

    super.init(window: window)
    window.delegate = self

    configureTabs()
    window.contentViewController = tabViewController
    observeLanguageChanges()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  func show() {
    guard let window else { return }
    AppDockPresence.track(.settings, window: window)
    launchAtLoginController.refresh()
    updateTabLabels()
    if !window.isVisible {
      window.center()
    }
    window.deminiaturize(nil)
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  func windowWillClose(_ notification: Notification) {
    let selectedIndex = tabViewController.selectedTabViewItemIndex
    videoTabController?.closeAllOverlayPreviews()
    previewActions.closeAllRecordingOverlayPreviews()
    languageCancellable?.cancel()
    languageCancellable = nil
    reviewerModeSheetController = nil
    videoTabController = nil
    tabDefinitions.removeAll()
    window?.contentViewController = nil
    AppDockPresence.release(.settings)
    onClose?(selectedIndex)
  }

  private func configureTabs() {
    tabViewController.tabStyle = .toolbar
    tabViewController.transitionOptions = []
    tabViewController.onSelectTab = { [weak self] _ in
      self?.updateWindowTitleForSelectedTab()
    }

    let generalTab = SettingsGeneralTabViewController(
      settings: settings,
      localizer: localizer,
      launchAtLoginController: launchAtLoginController
    )
    let appearanceTab = SettingsAppearanceTabViewController(
      settings: settings,
      localizer: localizer
    )
    let screenshotTab = SettingsScreenshotTabViewController(
      settings: settings,
      localizer: localizer,
      storeManager: storeManager,
      previewActions: previewActions
    )
    let videoTab = SettingsVideoTabViewController(
      settings: settings,
      localizer: localizer,
      previewActions: previewActions
    )
    videoTabController = videoTab

    let statisticsTab = StatisticsViewController(
      presentation: .settings,
      storeManager: storeManager,
      statisticsStore: statisticsStore,
      localizer: localizer,
      onUpgrade: presentPaywall
    )
    let licenseTab = StoreSettingsViewController(
      storeManager: storeManager,
      localizer: localizer,
      presentPaywall: presentPaywall
    )
    let aboutTab = SettingsAboutTabViewController(
      settings: settings,
      localizer: localizer,
      onPresentReviewerMode: { [weak self] in
        self?.presentReviewerModeSheet()
      }
    )

    tabDefinitions = [
      TabDefinition(identifier: "general", titleKey: "General", symbolName: "gearshape", viewController: generalTab),
      TabDefinition(identifier: "appearance", titleKey: "Appearance", symbolName: "paintpalette", viewController: appearanceTab),
      TabDefinition(identifier: "screenshot", titleKey: "Screenshot", symbolName: "camera", viewController: screenshotTab),
      TabDefinition(identifier: "video", titleKey: "Video", symbolName: "record.circle", viewController: videoTab),
      TabDefinition(identifier: "statistics", titleKey: "Statistics", symbolName: "chart.bar.xaxis", viewController: statisticsTab),
      TabDefinition(identifier: "license", titleKey: "License", symbolName: "sparkles", viewController: licenseTab),
      TabDefinition(identifier: "about", titleKey: "About", symbolName: "info.circle", viewController: aboutTab),
    ]

    for def in tabDefinitions {
      let item = NSTabViewItem(viewController: def.viewController)
      item.identifier = def.identifier
      item.label = localizer.string(def.titleKey)
      item.image = NSImage(systemSymbolName: def.symbolName, accessibilityDescription: item.label)
      tabViewController.addTabViewItem(item)
    }

    tabViewController.selectedTabViewItemIndex = tabDefinitions.indices.contains(initialSelectedTabIndex)
      ? initialSelectedTabIndex
      : 0
    updateTabLabels()
  }

  private func observeLanguageChanges() {
    languageCancellable = localizer.$language
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.updateTabLabels()
      }
  }

  private func updateTabLabels() {
    for (index, def) in tabDefinitions.enumerated() where tabViewController.tabViewItems.indices.contains(index) {
      let title = localizer.string(def.titleKey)
      let item = tabViewController.tabViewItems[index]
      def.viewController.title = title
      item.label = title
      item.image = NSImage(systemSymbolName: def.symbolName, accessibilityDescription: title)
    }
    updateWindowTitleForSelectedTab()
  }

  private func updateWindowTitleForSelectedTab() {
    let selectedIndex = tabViewController.selectedTabViewItemIndex
    if tabDefinitions.indices.contains(selectedIndex) {
      window?.title = localizer.string(tabDefinitions[selectedIndex].titleKey)
    }
  }

  private func presentReviewerModeSheet() {
    guard let window else { return }
    let sheet = ReviewerModeSheetController(storeManager: storeManager, localizer: localizer)
    reviewerModeSheetController = sheet
    sheet.presentSheet(for: window)
  }
}

@MainActor
private final class SettingsTabViewController: NSTabViewController {
  var onSelectTab: ((Int) -> Void)?

  override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
    super.tabView(tabView, didSelect: tabViewItem)
    onSelectTab?(selectedTabViewItemIndex)
  }
}
