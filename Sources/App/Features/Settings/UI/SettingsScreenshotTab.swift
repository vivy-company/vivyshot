import AppKit
import Combine

@MainActor
final class SettingsScreenshotTabViewController: SettingsFormTabViewController {
  private let storeManager: StoreManager
  private let previewActions: SettingsPreviewActions
  private var availableFamilies: [String] = AppSettings.availableTextFontFamilyNames()
  private weak var textPreviewLabel: NSTextField?

  init(
    settings: AppSettings,
    localizer: AppLocalizer,
    storeManager: StoreManager,
    previewActions: SettingsPreviewActions
  ) {
    self.storeManager = storeManager
    self.previewActions = previewActions
    super.init(settings: settings, localizer: localizer)
  }

  override func observeCommonChanges() {
    super.observeCommonChanges()
    storeManager.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.rebuildSections()
      }
      .store(in: &cancellables)
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    availableFamilies = AppSettings.availableTextFontFamilyNames()
    rebuildSections()
  }

  override func buildSections() -> [NSView] {
    [
      makeWindowScreenshotSection(),
      makeDrawingSection(),
      makeToolbarSection(),
      makeTextToolSection(),
      makeEffectsSection(),
    ]
  }

  private func makeWindowScreenshotSection() -> NSView {
    let styleRow = makePickerRow(
      label: localized("Style"),
      labelWidth: 90,
      popupWidth: 220,
      options: ScreenshotWindowCaptureStyle.allCases,
      selected: settings.screenshotWindowCaptureStyle,
      titleForOption: \.title
    ) { [weak self] style in
      self?.settings.setScreenshotWindowCaptureStyle(style)
    }

    return GroupedFormSectionView(
      headerTitle: localized("Window Screenshots"),
      footerText: localized("With Shadow matches the macOS window screenshot style and removes the background. Selected Area captures the window's visible rectangle from the screen."),
      rows: [styleRow]
    )
  }

  private func makeDrawingSection() -> NSView {
    let row = makeSliderRow(
      label: localized("Line Width"),
      labelWidth: 90,
      value: settings.drawingStrokeWidth,
      range: AppSettings.drawingStrokeWidthRange,
      step: 0.5,
      formatValue: { String(format: "%.1f pt", $0) },
      valueWidth: 62
    ) { [weak self] value in
      self?.settings.setDrawingStrokeWidth(value)
    }

    return GroupedFormSectionView(
      headerTitle: localized("Drawing"),
      footerText: localized("Applied to rectangle, circle, line, arrow, and paint tools."),
      rows: [row]
    )
  }

  private func makeToolbarSection() -> NSView {
    let note = AppKitUI.makeWrappingLabel(
      localized("Drag rows to reorder. Hidden tools won’t appear in screenshot toolbar."),
      font: .systemFont(ofSize: 11),
      color: .secondaryLabelColor
    )

    let reorderList = SettingsToolbarReorderListView<AnnotationTool>(
      displayedTools: settings.toolOrder,
      currentOrder: settings.toolOrder,
      localizer: localizer,
      isToolVisible: { [settings] tool in settings.isToolVisible(tool) },
      setToolVisible: { [settings] tool, visible in settings.setToolVisible(tool, isVisible: visible) },
      onMove: { [settings] source, destination in settings.moveTools(from: source, to: destination) }
    )

    let resetButton = ClosureButton(title: localized("Reset Toolbar")) { [weak self] in
      self?.settings.resetToolbarConfiguration()
    }

    return GroupedFormSectionView(
      headerTitle: localized("Toolbar"),
      rows: [note, reorderList, makeTrailingButtonRow([resetButton])]
    )
  }

  private func makeTextToolSection() -> NSView {
    let fontRow = makePickerRow(
      label: localized("Font"),
      labelWidth: 78,
      popupWidth: 190,
      options: availableFamilies,
      selected: settings.textFontName,
      titleForOption: { $0 }
    ) { [weak self] family in
      self?.settings.setTextFontName(family)
    }

    let previewLabel = AppKitUI.makeWrappingLabel(
      "The quick brown fox jumps over 123",
      font: resolvedPreviewFont(size: settings.textFontSize, family: settings.textFontName)
    )
    textPreviewLabel = previewLabel

    let sizeRow = makeSliderRow(
      label: localized("Size"),
      labelWidth: 78,
      value: settings.textFontSize,
      range: 10...48,
      step: 1,
      formatValue: { "\(Int($0.rounded())) pt" },
      valueWidth: 48
    ) { [weak self] newSize in
      guard let self else { return }
      self.settings.setTextFontSize(newSize)
      self.textPreviewLabel?.font = self.resolvedPreviewFont(size: newSize, family: self.settings.textFontName)
    }

    let previewRow = AppKitUI.makeLabeledRow(title: localized("Preview"), control: previewLabel, titleWidth: 78)

    let resetButton = ClosureButton(title: localized("Reset Text")) { [weak self] in
      self?.settings.resetTextSettings()
    }

    return GroupedFormSectionView(
      headerTitle: localized("Text Tool"),
      rows: [fontRow, sizeRow, previewRow, makeTrailingButtonRow([resetButton])]
    )
  }

  private func makeEffectsSection() -> NSView {
    let transitionRow = makePickerRow(
      label: localized("Transition"),
      labelWidth: 78,
      popupWidth: 150,
      options: CaptureTransitionStyle.allCases,
      selected: settings.captureTransitionStyle,
      titleForOption: \.title
    ) { [weak self] style in
      self?.settings.setCaptureTransitionStyle(style)
    }

    let isDisabled = settings.captureTransitionStyle == .none
    let speedRow = makeSliderRow(
      label: localized("Speed"),
      labelWidth: 78,
      value: settings.captureTransitionSpeed,
      range: 0.5...2.4,
      step: 0.05,
      formatValue: { String(format: "%.2fx", $0) },
      valueWidth: 54,
      isEnabled: !isDisabled
    ) { [weak self] value in
      self?.settings.setCaptureTransitionSpeed(value)
    }

    let strengthRow = makeSliderRow(
      label: localized("Strength"),
      labelWidth: 78,
      value: settings.captureTransitionIntensity,
      range: 0.2...1.0,
      step: 0.05,
      formatValue: { String(format: "%.0f%%", $0 * 100) },
      valueWidth: 54,
      isEnabled: !isDisabled
    ) { [weak self] value in
      self?.settings.setCaptureTransitionIntensity(value)
    }

    let helperText = storeManager.canUse(.captureTransitions)
      ? localized("Applied on capture enter and exit.")
      : localized("Preview is available. Real capture transitions require Pro.")
    let helperLabel = AppKitUI.makeWrappingLabel(helperText, font: .systemFont(ofSize: 11), color: .secondaryLabelColor)

    let previewButton = ClosureButton(title: localized("Preview")) { [weak self] in
      self?.previewActions.previewCaptureTransition()
    }
    previewButton.isEnabled = !isDisabled

    let resetButton = ClosureButton(title: localized("Reset Effects")) { [weak self] in
      self?.settings.resetCaptureTransitionSettings()
    }

    let bottomRow = NSStackView(views: [helperLabel, AppKitUI.makeSpacer(), previewButton, resetButton])
    bottomRow.orientation = .horizontal
    bottomRow.alignment = .centerY
    bottomRow.spacing = 8
    bottomRow.translatesAutoresizingMaskIntoConstraints = false

    return GroupedFormSectionView(
      headerTitle: localized("Effects"),
      rows: [transitionRow, speedRow, strengthRow, bottomRow]
    )
  }

  private func resolvedPreviewFont(size: Double, family: String) -> NSFont {
    if family == AppSettings.systemFontFamilyName {
      return .systemFont(ofSize: CGFloat(size), weight: .regular)
    }
    return NSFont(name: family, size: CGFloat(size)) ?? .systemFont(ofSize: CGFloat(size), weight: .regular)
  }
}
