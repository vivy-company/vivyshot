import AppKit
import Combine

@MainActor
final class SettingsGeneralTabViewController: SettingsFormTabViewController {
  private let launchAtLoginController: LaunchAtLoginController
  private(set) var isRecordingShortcut = false
  private(set) weak var shortcutField: ShortcutRecorderTextField?
  private(set) weak var recordShortcutButton: NSButton?
  private(set) weak var shortcutFooterLabel: NSTextField?

  init(
    settings: AppSettings,
    localizer: AppLocalizer,
    launchAtLoginController: LaunchAtLoginController
  ) {
    self.launchAtLoginController = launchAtLoginController
    super.init(settings: settings, localizer: localizer)
  }

  override func rebuildSections() {
    shortcutField?.onRecordingChange = nil
    super.rebuildSections()
  }

  override func observeCommonChanges() {
    super.observeCommonChanges()
    launchAtLoginController.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.rebuildSections()
      }
      .store(in: &cancellables)
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    launchAtLoginController.refresh()
  }

  override func buildSections() -> [NSView] {
    [
      makeLanguageSection(),
      makeStartupSection(),
      makeShortcutSection(),
      makeCaptureDefaultsSection(),
      makeScreenshotSavingSection(),
      makeVideoSavingSection(),
    ]
  }

  private func makeLanguageSection() -> NSView {
    let pickerRow = makePickerRow(
      label: localized("Language"),
      popupWidth: 220,
      options: AppLanguage.allCases,
      selected: settings.appLanguage,
      titleForOption: { [weak self] language in
        guard let self else { return language.nativeDisplayName }
        return language == .system ? self.localized(language.nativeDisplayName) : language.nativeDisplayName
      },
      onSelect: { [weak self] language in
        self?.settings.setAppLanguage(language)
      }
    )

    return GroupedFormSectionView(
      headerTitle: localized("App Language"),
      footerText: localized("System Default follows your macOS language."),
      rows: [pickerRow]
    )
  }

  private func makeStartupSection() -> NSView {
    let toggleRow = AppKitUI.makeSwitchRow(
      title: localized("Start VivyShot at login"),
      isOn: launchAtLoginController.isEnabled,
      controlSize: .small
    ) { [weak self] enabled in
      self?.launchAtLoginController.setEnabled(enabled)
    }

    return GroupedFormSectionView(
      headerTitle: localized("Startup"),
      footerText: launchAtLoginController.detailText
        ?? localized("Automatically launches the menu bar app after you sign in."),
      rows: [toggleRow]
    )
  }

  private func makeShortcutSection() -> NSView {
    let field = ShortcutRecorderTextField(frame: .zero)
    field.displayString = settings.captureShortcutDisplay
    field.stringValue = isRecordingShortcut ? "Press Shortcut" : settings.captureShortcutDisplay
    field.widthAnchor.constraint(equalToConstant: 240).isActive = true
    field.heightAnchor.constraint(greaterThanOrEqualToConstant: 28).isActive = true
    field.onCapture = { [weak self] keyCode, flags in
      guard let self else { return }
      self.isRecordingShortcut = false
      self.settings.setCaptureShortcut(keyCode: keyCode, modifierFlags: flags)
    }
    field.onRecordingChange = { [weak self] active in
      guard let self, self.isRecordingShortcut != active else { return }
      self.isRecordingShortcut = active
      self.updateShortcutRecordingControls()
    }
    shortcutField = field

    if isRecordingShortcut {
      DispatchQueue.main.async { [weak field] in
        guard let field, field.window != nil else { return }
        field.isRecording = true
        field.window?.makeFirstResponder(field)
      }
    }

    let fieldRow = AppKitUI.makeLabeledRow(title: localized("Shortcut"), control: field)

    let recordButton = ClosureButton(title: localized(isRecordingShortcut ? "Stop" : "Record")) { [weak self] in
      guard let self else { return }
      self.setShortcutRecordingActive(!self.isRecordingShortcut)
    }
    recordButton.bezelColor = isRecordingShortcut ? .systemRed : .controlAccentColor
    recordShortcutButton = recordButton

    let resetButton = ClosureButton(title: localized("Reset")) { [weak self] in
      guard let self else { return }
      self.setShortcutRecordingActive(false)
      self.settings.resetCaptureShortcut()
    }

    let buttonsRow = NSStackView(views: [recordButton, resetButton, AppKitUI.makeSpacer()])
    buttonsRow.orientation = .horizontal
    buttonsRow.alignment = .centerY
    buttonsRow.spacing = 8
    buttonsRow.translatesAutoresizingMaskIntoConstraints = false

    let section = GroupedFormSectionView(
      headerTitle: localized("Capture Shortcut"),
      footerText: shortcutFooterText,
      rows: [fieldRow, buttonsRow]
    )
    shortcutFooterLabel = section.footerLabel
    return section
  }

  private var shortcutFooterText: String {
    localized(
      isRecordingShortcut
        ? "Press the shortcut you want to use now. Esc cancels."
        : "Used to start capture from anywhere. Hold Command, Shift, Option, or Control while pressing a key."
    )
  }

  private func setShortcutRecordingActive(_ active: Bool) {
    isRecordingShortcut = active
    if let field = shortcutField {
      if field.isRecording != active {
        field.isRecording = active
      } else if active {
        field.window?.makeFirstResponder(field)
      }
    }
    updateShortcutRecordingControls()
  }

  private func updateShortcutRecordingControls() {
    recordShortcutButton?.title = localized(isRecordingShortcut ? "Stop" : "Record")
    recordShortcutButton?.bezelColor = isRecordingShortcut ? .systemRed : .controlAccentColor
    shortcutFooterLabel?.stringValue = shortcutFooterText
  }

  private func makeCaptureDefaultsSection() -> NSView {
    let showHelperRow = AppKitUI.makeSwitchRow(
      title: localized("Show Capture Helper"),
      isOn: settings.captureShowHelper,
      controlSize: .small
    ) { [weak self] value in
      self?.settings.setCaptureShowHelper(value)
    }

    let smartWindowRow = AppKitUI.makeSwitchRow(
      title: localized("Smart Window Selection"),
      isOn: settings.captureSmartWindowSelectionEnabled,
      controlSize: .small
    ) { [weak self] value in
      self?.settings.setCaptureSmartWindowSelectionEnabled(value)
    }

    let startInRow = makePickerRow(
      label: localized("Start In"),
      popupWidth: 220,
      options: CaptureContentType.allCases,
      selected: settings.defaultCaptureType,
      titleForOption: \.title
    ) { [weak self] type in
      self?.settings.setDefaultCaptureType(type)
    }

    return GroupedFormSectionView(
      headerTitle: localized("Capture Defaults"),
      footerText: localized("Turn off smart window selection if you prefer to draw an area before choosing a window."),
      rows: [showHelperRow, smartWindowRow, startInRow]
    )
  }

  private func makeScreenshotSavingSection() -> NSView {
    let hasLocation = settings.defaultSaveDirectoryURL != nil
    let folderRow = makeSaveFolderRow(
      title: localized("Folder"),
      displayText: saveDirectoryDisplay(settings.defaultSaveDirectoryURL),
      hasLocation: hasLocation,
      choose: { [weak self] in self?.chooseDefaultSaveDirectory() },
      reveal: { [weak self] in self?.revealDefaultSaveDirectoryInFinder() },
      clear: { [weak self] in self?.settings.setDefaultSaveDirectory(nil) }
    )

    let alwaysSaveRow = AppKitUI.makeSwitchRow(
      title: localized("Save screenshots without asking"),
      isOn: settings.alwaysSaveToDefaultDirectory,
      isEnabled: hasLocation,
      controlSize: .small
    ) { [weak self] value in
      self?.settings.setAlwaysSaveToDefaultDirectory(value)
    }

    let saveCopiedRow = AppKitUI.makeSwitchRow(
      title: localized("Also save copied screenshots"),
      isOn: settings.saveCopiedScreenshotsToDefaultDirectory,
      isEnabled: hasLocation,
      controlSize: .small
    ) { [weak self] value in
      self?.settings.setSaveCopiedScreenshotsToDefaultDirectory(value)
    }

    return GroupedFormSectionView(
      headerTitle: localized("Screenshot Saving"),
      footerText: localized("Choose where screenshot Save and copied-screenshot auto-saves write files."),
      rows: [folderRow, alwaysSaveRow, saveCopiedRow]
    )
  }

  private func makeVideoSavingSection() -> NSView {
    let hasLocation = settings.videoSaveDirectoryURL != nil
    let folderRow = makeSaveFolderRow(
      title: localized("Folder"),
      displayText: saveDirectoryDisplay(settings.videoSaveDirectoryURL),
      hasLocation: hasLocation,
      choose: { [weak self] in self?.chooseVideoSaveDirectory() },
      reveal: { [weak self] in self?.revealVideoSaveDirectoryInFinder() },
      clear: { [weak self] in self?.settings.setVideoSaveDirectory(nil) }
    )

    let skipDialogRow = AppKitUI.makeSwitchRow(
      title: localized("Save videos without asking"),
      isOn: settings.videoSaveSkipsDialog,
      isEnabled: hasLocation,
      controlSize: .small
    ) { [weak self] value in
      self?.settings.setVideoSaveSkipsDialog(value)
    }

    let saveCopiedRow = AppKitUI.makeSwitchRow(
      title: localized("Also save copied videos"),
      isOn: settings.saveCopiedVideosToDefaultDirectory,
      isEnabled: hasLocation,
      controlSize: .small
    ) { [weak self] value in
      self?.settings.setSaveCopiedVideosToDefaultDirectory(value)
    }

    let noteLabel = AppKitUI.makeWrappingLabel(
      localized("When enabled, the post-recording Save menu writes to the video folder instead of opening the save dialog."),
      font: .systemFont(ofSize: 11.5),
      color: .secondaryLabelColor
    )

    return GroupedFormSectionView(
      headerTitle: localized("Video Saving"),
      footerText: localized("Video exports still use the selected Save menu format, such as MP4, MOV, or GIF."),
      rows: [folderRow, skipDialogRow, saveCopiedRow, noteLabel]
    )
  }

  private func makeSaveFolderRow(
    title: String,
    displayText: String,
    hasLocation: Bool,
    choose: @escaping () -> Void,
    reveal: @escaping () -> Void,
    clear: @escaping () -> Void
  ) -> NSView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 8
    stack.translatesAutoresizingMaskIntoConstraints = false

    let pathLabel = AppKitUI.makeWrappingLabel(
      displayText,
      font: .monospacedSystemFont(ofSize: 12, weight: .regular),
      color: hasLocation ? .labelColor : .secondaryLabelColor,
      alignment: .right
    )
    pathLabel.maximumNumberOfLines = 2
    let topRow = AppKitUI.makeLabeledRow(title: title, control: pathLabel)
    stack.addArrangedSubview(topRow)
    topRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    let buttonsRow = NSStackView()
    buttonsRow.orientation = .horizontal
    buttonsRow.alignment = .centerY
    buttonsRow.spacing = 8
    buttonsRow.translatesAutoresizingMaskIntoConstraints = false
    buttonsRow.addArrangedSubview(ClosureButton(title: localized(hasLocation ? "Change…" : "Choose Folder…"), onAction: choose))
    if hasLocation {
      buttonsRow.addArrangedSubview(ClosureButton(title: localized("Show in Finder"), onAction: reveal))
      buttonsRow.addArrangedSubview(ClosureButton(title: localized("Clear"), onAction: clear))
    }
    buttonsRow.addArrangedSubview(AppKitUI.makeSpacer())

    stack.addArrangedSubview(buttonsRow)
    buttonsRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    return stack
  }

  private func saveDirectoryDisplay(_ url: URL?) -> String {
    guard let url else {
      return localized("No folder selected")
    }
    return (url.path as NSString).abbreviatingWithTildeInPath
  }

  private func chooseDefaultSaveDirectory() {
    let panel = saveDirectoryPanel(
      title: "Choose Default Save Folder",
      initialDirectory: settings.defaultSaveDirectoryURL,
      fallbackDirectory: FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
    )
    if panel.runModal() == .OK {
      settings.setDefaultSaveDirectory(panel.url)
    }
  }

  private func chooseVideoSaveDirectory() {
    let panel = saveDirectoryPanel(
      title: "Choose Video Save Folder",
      initialDirectory: settings.videoSaveDirectoryURL,
      fallbackDirectory: settings.defaultSaveDirectoryURL
        ?? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
    )
    if panel.runModal() == .OK {
      settings.setVideoSaveDirectory(panel.url)
    }
  }

  private func saveDirectoryPanel(
    title: String.LocalizationValue,
    initialDirectory: URL?,
    fallbackDirectory: URL?
  ) -> NSOpenPanel {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = true
    panel.prompt = localized("Choose")
    panel.title = localized(title)
    panel.directoryURL = initialDirectory ?? fallbackDirectory
    return panel
  }

  private func revealDefaultSaveDirectoryInFinder() {
    guard let url = settings.defaultSaveDirectoryURL else { return }
    NSWorkspace.shared.activateFileViewerSelecting([url])
  }

  private func revealVideoSaveDirectoryInFinder() {
    guard let url = settings.videoSaveDirectoryURL else { return }
    NSWorkspace.shared.activateFileViewerSelecting([url])
  }
}
