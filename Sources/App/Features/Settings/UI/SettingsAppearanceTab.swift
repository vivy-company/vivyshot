import AppKit

@MainActor
final class SettingsAppearanceTabViewController: SettingsFormTabViewController {
  override func buildSections() -> [NSView] {
    let colorWell = SettingsColorWell(color: settings.toolbarAccentColor) { [weak self] newColor in
      self?.performInPlaceMutation {
        self?.settings.setToolbarAccentColor(newColor)
      }
    }
    NSLayoutConstraint.activate([
      colorWell.widthAnchor.constraint(equalToConstant: 44),
      colorWell.heightAnchor.constraint(equalToConstant: 24),
    ])
    let accentRow = AppKitUI.makeLabeledRow(title: localized("Accent"), control: colorWell, titleWidth: 90)

    let mainActionRow = makePickerRow(
      label: localized("Main Action"),
      labelWidth: 90,
      popupWidth: 190,
      options: ScreenshotMainAction.allCases,
      selected: settings.screenshotMainAction,
      titleForOption: \.title
    ) { [weak self] action in
      self?.settings.setScreenshotMainAction(action)
    }

    let caption = AppKitUI.makeWrappingLabel(
      localized("Applied to screenshot main action and video record button."),
      font: .systemFont(ofSize: 11),
      color: .secondaryLabelColor
    )

    return [
      GroupedFormSectionView(
        headerTitle: localized("Appearance"),
        rows: [accentRow, mainActionRow, caption]
      )
    ]
  }
}

@MainActor
private final class SettingsColorWell: NSColorWell {
  private var onColorChange: ((NSColor) -> Void)?

  init(color: NSColor, onColorChange: @escaping (NSColor) -> Void) {
    self.onColorChange = onColorChange
    super.init(frame: .zero)
    self.color = color
    self.supportsAlpha = false
    self.target = self
    self.action = #selector(handleColorChange)
    translatesAutoresizingMaskIntoConstraints = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  @objc
  private func handleColorChange() {
    onColorChange?(color)
  }
}
