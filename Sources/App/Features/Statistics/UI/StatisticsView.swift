import AppKit
import Combine

/// Statistics screen reused inside settings and in the standalone statistics window.
@MainActor
final class StatisticsViewController: NSViewController {
  enum Presentation {
    case settings
    case window
  }

  private let presentation: Presentation
  private let storeManager: StoreManager
  private let statisticsStore: StatisticsStore
  private let localizer: AppLocalizer
  private let onUpgrade: () -> Void
  private let viewModel = StatisticsViewModel()

  private var selectedRange: StatisticsGraphRange = .sixMonths
  private var selectedDetailRange: StatisticsGraphRange = .sixMonths
  private let contentView = StatisticsRootContentView()
  private var cancellables: Set<AnyCancellable> = []
  private var changeStreamTask: Task<Void, Never>?

  private var hasFullStatisticsAccess: Bool {
    #if DEBUG
    storeManager.canUse(.statistics) || viewModel.debugPreviewEnabled
    #else
    storeManager.canUse(.statistics)
    #endif
  }

  init(
    presentation: Presentation,
    storeManager: StoreManager,
    statisticsStore: StatisticsStore,
    localizer: AppLocalizer = AppLocalizer.shared,
    onUpgrade: @escaping () -> Void
  ) {
    self.presentation = presentation
    self.storeManager = storeManager
    self.statisticsStore = statisticsStore
    self.localizer = localizer
    self.onUpgrade = onUpgrade
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  deinit {
    changeStreamTask?.cancel()
  }

  override func loadView() {
    let rootView = NSView()
    view = rootView

    let scrollView = AppKitUI.makeScrollableDocumentView(
      content: contentView,
      maxContentWidth: presentation == .settings ? 560 : nil,
      edgeInsets: NSEdgeInsets(top: 16, left: 18, bottom: 20, right: 18)
    )
    rootView.addSubview(scrollView)
    NSLayoutConstraint.activate([
      scrollView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
      scrollView.topAnchor.constraint(equalTo: rootView.topAnchor),
      scrollView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
    ])

    renderContent()
  }

  override func viewWillAppear() {
    super.viewWillAppear()
    observeUpdates()
    startListeningToStatisticsChanges()
  }

  override func viewWillDisappear() {
    super.viewWillDisappear()
    stopObserving()
  }

  func refreshData() {
    guard isViewLoaded, view.window != nil else { return }
    Task { [weak self] in
      guard let self else { return }
      await self.storeManager.refreshEntitlements()
      await self.viewModel.refresh(statisticsStore: self.statisticsStore)
    }
  }

  private func stopObserving() {
    changeStreamTask?.cancel()
    changeStreamTask = nil
    cancellables.removeAll()
  }

  private func startListeningToStatisticsChanges() {
    changeStreamTask?.cancel()
    changeStreamTask = Task { [weak self] in
      guard let self else { return }
      await self.storeManager.refreshEntitlements()
      await self.viewModel.refresh(statisticsStore: self.statisticsStore)
      let changes = await self.statisticsStore.changeStream()
      for await _ in changes {
        if Task.isCancelled { break }
        await self.viewModel.refresh(statisticsStore: self.statisticsStore)
      }
    }
  }

  private func observeUpdates() {
    cancellables.removeAll()
    viewModel.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.renderContent()
      }
      .store(in: &cancellables)

    storeManager.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.renderContent()
      }
      .store(in: &cancellables)

    localizer.$language
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.renderContent()
      }
      .store(in: &cancellables)

    NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.refreshData()
      }
      .store(in: &cancellables)
  }

  private func renderContent() {
    contentView.render(
      viewModel: viewModel,
      storeManager: storeManager,
      localizer: localizer,
      accentColor: .controlAccentColor,
      presentation: presentation,
      hasFullAccess: hasFullStatisticsAccess,
      selectedRange: selectedRange,
      selectedDetailRange: selectedDetailRange,
      onSelectRange: { [weak self] range in
        self?.selectedRange = range
        self?.renderContent()
      },
      onSelectDetailRange: { [weak self] range in
        self?.selectedDetailRange = range
        self?.renderContent()
      },
      onUpgrade: onUpgrade,
      onToggleDebugPreview: { [weak self] in
        #if DEBUG
        self?.viewModel.debugPreviewEnabled.toggle()
        #endif
      }
    )
    updateWindowSubtitleIfNeeded()
  }

  private func updateWindowSubtitleIfNeeded() {
    guard presentation == .window, let window = view.window else { return }
    window.title = localizer.string("Statistics")
    window.subtitle = hasFullStatisticsAccess
      ? localizer.string("Local capture totals, streaks, history, and milestones for this Mac.")
      : localizer.string("Local capture totals and recent activity for this Mac.")
  }
}
