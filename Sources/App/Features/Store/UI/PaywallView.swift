import AppKit
import Combine
import StoreKit

@MainActor
final class PaywallViewController: NSViewController {
  let storeManager: StoreManager
  let localizer: AppLocalizer
  let dismissPaywall: () -> Void

  var selectedPlan: PlanKind = .lifetime
  var showSuccess = false

  let contentStack = NSStackView()
  let footerContainer = NSView()
  var successOverlayView: NSView?
  private var cancellables: Set<AnyCancellable> = []

  init(
    storeManager: StoreManager,
    localizer: AppLocalizer,
    dismissPaywall: @escaping () -> Void
  ) {
    self.storeManager = storeManager
    self.localizer = localizer
    self.dismissPaywall = dismissPaywall
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func loadView() {
    let rootView = NSView(frame: CGRect(x: 0, y: 0, width: sheetWidth, height: sheetHeight))
    rootView.wantsLayer = true
    rootView.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
    view = rootView

    contentStack.orientation = .vertical
    contentStack.alignment = .leading
    contentStack.spacing = 18
    contentStack.translatesAutoresizingMaskIntoConstraints = false

    let scrollView = AppKitUI.makeScrollableDocumentView(
      content: contentStack,
      edgeInsets: NSEdgeInsets(top: 18, left: 22, bottom: 18, right: 22)
    )
    rootView.addSubview(scrollView)

    footerContainer.translatesAutoresizingMaskIntoConstraints = false
    footerContainer.wantsLayer = true
    footerContainer.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
    rootView.addSubview(footerContainer)

    NSLayoutConstraint.activate([
      scrollView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
      scrollView.topAnchor.constraint(equalTo: rootView.topAnchor),
      scrollView.bottomAnchor.constraint(equalTo: footerContainer.topAnchor),

      footerContainer.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
      footerContainer.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
      footerContainer.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
    ])

    rebuildUI()
    observeState()
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    Task { [weak self] in
      guard let self else { return }
      await self.storeManager.loadProducts()
      await self.storeManager.refreshEntitlements()
      self.selectedPlan = self.defaultPlan
      self.rebuildUI()
    }
  }

  private func observeState() {
    storeManager.$purchaseState
      .dropFirst()
      .receive(on: RunLoop.main)
      .sink { [weak self] newState in
        self?.handlePurchaseStateChange(newState)
        self?.rebuildUI()
      }
      .store(in: &cancellables)

    storeManager.$restoreState
      .dropFirst()
      .receive(on: RunLoop.main)
      .sink { [weak self] newState in
        self?.handleRestoreStateChange(newState)
        self?.rebuildUI()
      }
      .store(in: &cancellables)

    storeManager.$products
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        guard let self else { return }
        if !self.availablePlans.contains(self.selectedPlan) {
          self.selectedPlan = self.defaultPlan
        }
        self.rebuildUI()
      }
      .store(in: &cancellables)

    storeManager.$entitlement
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        guard let self else { return }
        if !self.availablePlans.contains(self.selectedPlan) {
          self.selectedPlan = self.defaultPlan
        }
        self.rebuildUI()
      }
      .store(in: &cancellables)

    localizer.$language
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.rebuildUI()
      }
      .store(in: &cancellables)
  }

  func presentAlert(title: String, message: String, isRestore: Bool) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.alertStyle = .informational
    alert.addButton(withTitle: localized("OK"))

    let resetState = { [weak self] in
      guard let self else { return }
      if isRestore {
        self.storeManager.restoreState = .idle
      } else {
        self.storeManager.purchaseState = .idle
      }
    }

    if let window = view.window {
      alert.beginSheetModal(for: window) { _ in
        MainActor.assumeIsolated {
          resetState()
        }
      }
    } else {
      alert.runModal()
      resetState()
    }
  }
}
