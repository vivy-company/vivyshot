import AppKit

@MainActor
final class SettingsVideoTabViewController: SettingsFormTabViewController {
  private let previewActions: SettingsPreviewActions
  private var visibleOverlayPreviews: Set<RecordingOverlaySettingsPreviewKind> = []
  private let overlaySettingsLabelWidth: CGFloat = 108

  init(
    settings: AppSettings,
    localizer: AppLocalizer,
    previewActions: SettingsPreviewActions
  ) {
    self.previewActions = previewActions
    super.init(settings: settings, localizer: localizer)
  }

  func closeAllOverlayPreviews() {
    previewActions.closeAllRecordingOverlayPreviews()
    visibleOverlayPreviews.removeAll()
  }

  override func buildSections() -> [NSView] {
    [
      makeRecordingSection(),
      makeWindowRecordingSection(),
      makeAudioSection(),
      makeWebcamOverlaySection(),
      makePointerEffectsSection(),
      makeAdvancedCaptureSection(),
      makeRecordingToolbarSection(),
    ]
  }

  private func makeRecordingSection() -> NSView {
    GroupedFormSectionView(
      headerTitle: localized("Recording"),
      rows: [
        makePickerRow(
          label: localized("Encoder"),
          labelWidth: 150,
          popupWidth: 220,
          options: RecordingEncoder.allCases,
          selected: settings.recordingEncoder,
          titleForOption: \.title
        ) { [weak self] encoder in
          self?.settings.setRecordingEncoder(encoder)
        },
        makePickerRow(
          label: localized("Frame Rate"),
          labelWidth: 150,
          popupWidth: 190,
          options: RecordingFrameRate.allCases,
          selected: settings.recordingFrameRate,
          titleForOption: \.title
        ) { [weak self] rate in
          self?.settings.setRecordingFrameRate(rate)
        },
        makePickerRow(
          label: localized("Countdown"),
          labelWidth: 150,
          popupWidth: 190,
          options: RecordingCountdown.allCases,
          selected: settings.recordingCountdown,
          titleForOption: \.title
        ) { [weak self] countdown in
          self?.settings.setRecordingCountdown(countdown)
        },
        makePickerRow(
          label: localized("Color & Dynamic Range"),
          labelWidth: 150,
          popupWidth: 230,
          options: RecordingColorProfile.allCases,
          selected: settings.recordingColorProfile,
          titleForOption: \.title
        ) { [weak self] profile in
          self?.settings.setRecordingColorProfile(profile)
        },
      ]
    )
  }

  private func makeWindowRecordingSection() -> NSView {
    GroupedFormSectionView(
      headerTitle: localized("Window Recordings"),
      footerText: localized("Window Only records the selected app window without the surrounding desktop. Selected Area records the rectangle shown in the editor."),
      rows: [
        makePickerRow(
          label: localized("Capture"),
          labelWidth: 150,
          popupWidth: 220,
          options: RecordingWindowCaptureStyle.allCases,
          selected: settings.recordingWindowCaptureStyle,
          titleForOption: \.title
        ) { [weak self] style in
          self?.settings.setRecordingWindowCaptureStyle(style)
        }
      ]
    )
  }

  private func makeAudioSection() -> NSView {
    GroupedFormSectionView(
      headerTitle: localized("Audio"),
      rows: [
        AppKitUI.makeSwitchRow(
          title: localized("Record system audio"),
          isOn: settings.recordSystemAudio,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setVideoRecordSystemAudio(value)
        },
        AppKitUI.makeSwitchRow(
          title: localized("Record microphone"),
          isOn: settings.recordMicrophone,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setVideoRecordMicrophone(value)
        },
        AppKitUI.makeSwitchRow(
          title: localized("Include VivyShot audio"),
          isOn: settings.recordingIncludesAppAudio,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setRecordingIncludesAppAudio(value)
        },
      ]
    )
  }

  private func makeWebcamOverlaySection() -> NSView {
    GroupedFormSectionView(
      headerTitle: localized("Camera"),
      rows: [
        AppKitUI.makeSwitchRow(
          title: localized("Show camera by default"),
          isOn: settings.showWebcam,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setVideoShowWebcam(value)
        },
        makeSliderRow(
          label: localized("Camera Size"),
          labelWidth: overlaySettingsLabelWidth,
          value: settings.webcamOverlayNormalizedWidth,
          range: AppSettings.webcamOverlaySizeRange,
          step: 0.01,
          formatValue: { "\(Int(($0 * 100).rounded()))%" },
          valueWidth: 54
        ) { [weak self] value in
          self?.settings.setWebcamOverlayWidth(value)
        },
        makePickerRow(
          label: localized("Camera Shape"),
          labelWidth: overlaySettingsLabelWidth,
          popupWidth: 190,
          options: WebcamShape.allCases,
          selected: settings.webcamOverlayShape,
          titleForOption: \.title
        ) { [weak self] shape in
          self?.settings.setWebcamOverlayShape(shape)
        },
        makePickerRow(
          label: localized("Aspect Ratio"),
          labelWidth: overlaySettingsLabelWidth,
          popupWidth: 190,
          options: WebcamAspectRatio.allCases,
          selected: settings.webcamOverlayAspectRatio,
          titleForOption: \.title,
          isEnabled: settings.webcamOverlayShape != .circle
        ) { [weak self] aspect in
          self?.settings.setWebcamOverlayAspectRatio(aspect)
        },
        makeOverlayPreviewActionsRow(.webcam) { [weak self] in
          self?.settings.resetWebcamOverlayPlacement()
        },
      ]
    )
  }

  private func makePointerEffectsSection() -> NSView {
    GroupedFormSectionView(
      headerTitle: localized("Pointer & Effects"),
      rows: [
        AppKitUI.makeSwitchRow(
          title: localized("Show pointer"),
          isOn: settings.recordingShowsPointer,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setRecordingShowsPointer(value)
        },
        AppKitUI.makeSwitchRow(
          title: localized("Highlight mouse clicks"),
          isOn: settings.highlightMouseClicks,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setVideoHighlightMouseClicks(value)
        },
        makePickerRow(
          label: localized("Click Style"),
          labelWidth: overlaySettingsLabelWidth,
          popupWidth: 190,
          options: MouseClickHighlightStyle.allCases,
          selected: settings.mouseClickHighlightStyle,
          titleForOption: \.title,
          isEnabled: settings.highlightMouseClicks
        ) { [weak self] style in
          self?.settings.setMouseClickHighlightStyle(style)
        },
        AppKitUI.makeSwitchRow(
          title: localized("Show keystrokes by default"),
          isOn: settings.highlightKeystrokes,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setVideoHighlightKeystrokes(value)
        },
        makePickerRow(
          label: localized("Key Style"),
          labelWidth: overlaySettingsLabelWidth,
          popupWidth: 190,
          options: KeystrokeStyle.allCases,
          selected: settings.keystrokeOverlayStyle,
          titleForOption: \.title
        ) { [weak self] style in
          self?.settings.setKeystrokeOverlayStyle(style)
        },
        makeSliderRow(
          label: localized("Key Size"),
          labelWidth: overlaySettingsLabelWidth,
          value: settings.keystrokeOverlayNormalizedWidth,
          range: AppSettings.keystrokeOverlaySizeRange,
          step: 0.01,
          formatValue: { "\(Int(($0 * 100).rounded()))%" },
          valueWidth: 54
        ) { [weak self] value in
          self?.settings.setKeystrokeOverlayScale(value)
        },
        makeOverlayPreviewActionsRow(.keystroke) { [weak self] in
          self?.settings.resetKeystrokeOverlayPlacement()
        },
      ]
    )
  }

  private func makeAdvancedCaptureSection() -> NSView {
    let resetButton = ClosureButton(title: localized("Reset Recording Settings")) { [weak self] in
      self?.settings.resetVideoCaptureSettings()
    }

    return GroupedFormSectionView(
      headerTitle: localized("Advanced Capture"),
      rows: [
        makePickerRow(
          label: localized("Capture Resolution"),
          labelWidth: 150,
          popupWidth: 190,
          options: RecordingCaptureResolution.allCases,
          selected: settings.recordingCaptureResolution,
          titleForOption: \.title
        ) { [weak self] resolution in
          self?.settings.setRecordingCaptureResolution(resolution)
        },
        makePickerRow(
          label: localized("Capture Buffering"),
          labelWidth: 150,
          popupWidth: 190,
          options: RecordingCaptureBuffering.allCases,
          selected: settings.recordingCaptureBuffering,
          titleForOption: \.title
        ) { [weak self] buffering in
          self?.settings.setRecordingCaptureBuffering(buffering)
        },
        AppKitUI.makeSwitchRow(
          title: localized("System Click Rings"),
          isOn: settings.recordingShowsSystemClickRings,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setRecordingShowsSystemClickRings(value)
        },
        AppKitUI.makeSwitchRow(
          title: localized("Hide notifications (best effort)"),
          isOn: settings.hideNotificationsBestEffort,
          controlSize: .small
        ) { [weak self] value in
          self?.settings.setVideoHideNotificationsBestEffort(value)
        },
        makeTrailingButtonRow([resetButton]),
      ]
    )
  }

  private func makeRecordingToolbarSection() -> NSView {
    let note = AppKitUI.makeWrappingLabel(
      localized("Drag rows to reorder. Hidden tools won’t appear in video toolbar."),
      font: .systemFont(ofSize: 11),
      color: .secondaryLabelColor
    )

    let reorderList = SettingsToolbarReorderListView<RecordingTool>(
      displayedTools: settings.recordingToolOrder,
      currentOrder: settings.recordingToolOrder,
      localizer: localizer,
      isToolVisible: { [settings] tool in settings.isRecordingToolVisible(tool) },
      setToolVisible: { [settings] tool, visible in settings.setRecordingToolVisible(tool, isVisible: visible) },
      onMove: { [settings] source, destination in settings.moveVideoTools(from: source, to: destination) }
    )

    let resetButton = ClosureButton(title: localized("Reset Video Toolbar")) { [weak self] in
      self?.settings.resetVideoToolbarConfiguration()
    }

    return GroupedFormSectionView(
      headerTitle: localized("Toolbar"),
      rows: [note, reorderList, makeTrailingButtonRow([resetButton])]
    )
  }

  private func makeOverlayPreviewActionsRow(
    _ kind: RecordingOverlaySettingsPreviewKind,
    reset: @escaping () -> Void
  ) -> NSView {
    let isVisible = visibleOverlayPreviews.contains(kind)
    let toggleButton = ClosureButton(title: localized(isVisible ? "Hide Preview" : "Show Preview")) { [weak self] in
      self?.toggleOverlayPreview(kind)
    }
    let resetButton = ClosureButton(title: localized("Reset Placement"), onAction: reset)
    let row = NSStackView(views: [toggleButton, AppKitUI.makeSpacer(), resetButton])
    row.orientation = .horizontal
    row.alignment = .centerY
    row.translatesAutoresizingMaskIntoConstraints = false
    return row
  }

  private func toggleOverlayPreview(_ kind: RecordingOverlaySettingsPreviewKind) {
    if visibleOverlayPreviews.contains(kind) {
      previewActions.closeRecordingOverlayPreview(kind)
      visibleOverlayPreviews.remove(kind)
    } else {
      previewActions.showRecordingOverlayPreview(kind, settings) { [weak self] closedKind in
        self?.visibleOverlayPreviews.remove(closedKind)
        self?.rebuildSections()
      }
      visibleOverlayPreviews.insert(kind)
    }
    rebuildSections()
  }
}
