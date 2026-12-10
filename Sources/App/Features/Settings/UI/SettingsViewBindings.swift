import AppKit
import Combine

/// Explicit visibility/invalidation state machine for tabs that defer rebuilds while hidden.
enum TabRebuildState: Equatable {
  case hiddenClean
  case hiddenDirty
  case visibleIdle
  case visibleRebuildScheduled

  mutating func handleWillAppear() -> Bool {
    switch self {
    case .hiddenDirty:
      self = .visibleIdle
      return true
    case .hiddenClean, .visibleIdle:
      self = .visibleIdle
      return false
    case .visibleRebuildScheduled:
      return false
    }
  }

  mutating func handleWillDisappear() {
    switch self {
    case .visibleRebuildScheduled, .hiddenDirty:
      self = .hiddenDirty
    case .visibleIdle, .hiddenClean:
      self = .hiddenClean
    }
  }

  /// Returns `true` when the caller should schedule a coalesced async rebuild.
  mutating func markDirty() -> Bool {
    switch self {
    case .hiddenClean, .hiddenDirty:
      self = .hiddenDirty
      return false
    case .visibleIdle:
      self = .visibleRebuildScheduled
      return true
    case .visibleRebuildScheduled:
      return false
    }
  }

  /// Returns `true` if the tab is still visible and should perform the scheduled rebuild now.
  mutating func consumeScheduledRebuild() -> Bool {
    switch self {
    case .visibleRebuildScheduled:
      self = .visibleIdle
      return true
    case .hiddenClean, .hiddenDirty, .visibleIdle:
      return false
    }
  }
}

/// Base view controller for scrollable grouped-section AppKit settings tabs.
@MainActor
class SettingsFormTabViewController: NSViewController {
  let settings: AppSettings
  let localizer: AppLocalizer
  let contentStack = NSStackView()
  var cancellables: Set<AnyCancellable> = []
  private var suppressRebuildDepth = 0
  private var rebuildState: TabRebuildState = .hiddenClean

  init(settings: AppSettings, localizer: AppLocalizer) {
    self.settings = settings
    self.localizer = localizer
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

    rebuildSections()
    observeCommonChanges()
  }

  override func viewWillAppear() {
    super.viewWillAppear()
    if rebuildState.handleWillAppear() {
      rebuildSections()
    }
  }

  override func viewWillDisappear() {
    super.viewWillDisappear()
    rebuildState.handleWillDisappear()
  }

  func observeCommonChanges() {
    settings.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        guard let self, self.suppressRebuildDepth == 0 else { return }
        self.requestRebuild()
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
      self.rebuildSections()
    }
  }

  func performInPlaceMutation(_ mutation: () -> Void) {
    suppressRebuildDepth += 1
    mutation()
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.suppressRebuildDepth = max(0, self.suppressRebuildDepth - 1)
    }
  }

  func rebuildSections() {
    for subview in contentStack.arrangedSubviews {
      contentStack.removeArrangedSubview(subview)
      subview.removeFromSuperview()
    }
    for section in buildSections() {
      contentStack.addArrangedSubview(section)
      section.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
    }
  }

  func buildSections() -> [NSView] {
    []
  }

  func localized(_ value: String.LocalizationValue) -> String {
    localizer.string(value)
  }

  func localized(_ value: String) -> String {
    localizer.string(value)
  }

  func makePickerRow<Option: Equatable>(
    label: String,
    labelWidth: CGFloat? = nil,
    popupWidth: CGFloat = 190,
    options: [Option],
    selected: Option,
    titleForOption: (Option) -> String,
    isEnabled: Bool = true,
    onSelect: @escaping (Option) -> Void
  ) -> NSView {
    let selectedIndex = options.firstIndex(of: selected) ?? 0
    let popup = ClosurePopUpButton(titles: options.map(titleForOption), selectedIndex: selectedIndex) { index in
      guard options.indices.contains(index) else { return }
      onSelect(options[index])
    }
    popup.isEnabled = isEnabled
    popup.widthAnchor.constraint(equalToConstant: popupWidth).isActive = true
    let row = AppKitUI.makeLabeledRow(title: label, control: popup, titleWidth: labelWidth)
    if !isEnabled {
      row.alphaValue = 0.55
    }
    return row
  }

  func makeSliderRow(
    label: String,
    labelWidth: CGFloat = 90,
    value: Double,
    range: ClosedRange<Double>,
    step: Double,
    formatValue: @escaping (Double) -> String,
    valueWidth: CGFloat = 56,
    isEnabled: Bool = true,
    onChange: @escaping (Double) -> Void
  ) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 10
    row.translatesAutoresizingMaskIntoConstraints = false

    let titleLabel = AppKitUI.makeLabel(label, font: .systemFont(ofSize: 13), color: .labelColor)
    titleLabel.widthAnchor.constraint(equalToConstant: labelWidth).isActive = true

    let readout = AppKitUI.makeLabel(
      formatValue(value),
      font: .monospacedSystemFont(ofSize: 12, weight: .semibold),
      color: .labelColor,
      alignment: .right
    )
    readout.widthAnchor.constraint(equalToConstant: valueWidth).isActive = true

    let slider = ClosureSlider(value: value, range: range, step: step) { [weak self, weak readout] newValue in
      readout?.stringValue = formatValue(newValue)
      self?.performInPlaceMutation {
        onChange(newValue)
      }
    }
    slider.isEnabled = isEnabled

    row.addArrangedSubview(titleLabel)
    row.addArrangedSubview(slider)
    row.addArrangedSubview(readout)
    if !isEnabled {
      row.alphaValue = 0.55
    }
    return row
  }

  func makeTrailingButtonRow(_ buttons: [NSButton]) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 8
    row.translatesAutoresizingMaskIntoConstraints = false
    row.addArrangedSubview(AppKitUI.makeSpacer())
    for button in buttons {
      row.addArrangedSubview(button)
    }
    return row
  }
}
