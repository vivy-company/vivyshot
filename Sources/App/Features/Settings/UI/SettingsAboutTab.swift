import AppKit

@MainActor
final class SettingsAboutTabViewController: SettingsFormTabViewController {
  private let onPresentReviewerMode: () -> Void

  init(
    settings: AppSettings,
    localizer: AppLocalizer,
    onPresentReviewerMode: @escaping () -> Void
  ) {
    self.onPresentReviewerMode = onPresentReviewerMode
    super.init(settings: settings, localizer: localizer)
  }

  private var appVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1"
  }

  private var buildNumber: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
  }

  override func buildSections() -> [NSView] {
    [
      makeHeroSection(),
      makeLinksSection(),
      makeContactSection(),
      makeAppsSection(),
    ]
  }

  private func makeHeroSection() -> NSView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 14
    stack.translatesAutoresizingMaskIntoConstraints = false

    let iconContainer = NSView()
    iconContainer.wantsLayer = true
    iconContainer.layer?.shadowColor = NSColor.black.cgColor
    iconContainer.layer?.shadowOpacity = 0.12
    iconContainer.layer?.shadowRadius = 8
    iconContainer.layer?.shadowOffset = CGSize(width: 0, height: -4)
    iconContainer.translatesAutoresizingMaskIntoConstraints = false

    let iconView = NSImageView(image: NSApp.applicationIconImage)
    iconView.imageScaling = .scaleProportionallyUpOrDown
    iconView.wantsLayer = true
    iconView.layer?.cornerRadius = 18
    iconView.layer?.cornerCurve = .continuous
    iconView.layer?.masksToBounds = true
    iconView.translatesAutoresizingMaskIntoConstraints = false
    iconContainer.addSubview(iconView)

    NSLayoutConstraint.activate([
      iconContainer.widthAnchor.constraint(equalToConstant: 80),
      iconContainer.heightAnchor.constraint(equalToConstant: 80),
      iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor),
      iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor),
      iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor),
      iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor),
    ])

    let titleLabel = AppKitUI.makeLabel("VivyShot", font: .systemFont(ofSize: 22, weight: .bold), alignment: .center)
    let subtitleLabel = AppKitUI.makeWrappingLabel(
      localized("Screen capture and recording for macOS."),
      font: .systemFont(ofSize: 13),
      color: .secondaryLabelColor,
      alignment: .center
    )
    let descriptionLabel = AppKitUI.makeWrappingLabel(
      localized("Capture a region, window, or screen, then annotate screenshots, trim recordings, and export when you are done."),
      font: .systemFont(ofSize: 11.5),
      color: .secondaryLabelColor,
      alignment: .center
    )

    let versionView = MultiTapVersionLabel(
      text: String(format: localized("Version %@ (%@)"), appVersion, buildNumber),
      requiredTaps: 7,
      onTriggered: onPresentReviewerMode
    )

    stack.addArrangedSubview(iconContainer)
    stack.addArrangedSubview(titleLabel)
    stack.addArrangedSubview(subtitleLabel)
    stack.addArrangedSubview(descriptionLabel)
    stack.addArrangedSubview(versionView)
    subtitleLabel.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    descriptionLabel.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    return GroupedFormSectionView(rows: [stack], rowVerticalInset: 20)
  }

  private func makeLinksSection() -> NSView {
    GroupedFormSectionView(
      headerTitle: localized("Links"),
      rows: [
        AboutLinkRowView(
          title: localized("Website"),
          systemImage: "globe",
          url: URL(string: "https://vivyshot.com")!
        ),
        AboutLinkRowView(
          title: localized("Privacy Policy"),
          systemImage: "hand.raised",
          url: URL(string: "https://vivyshot.com/privacy")!
        ),
        AboutLinkRowView(
          title: localized("Terms of Use"),
          systemImage: "doc.text",
          url: URL(string: "https://vivyshot.com/terms")!
        ),
      ]
    )
  }

  private func makeContactSection() -> NSView {
    GroupedFormSectionView(
      headerTitle: localized("Get in Touch"),
      rows: [
        AboutLinkRowView(
          title: localized("Developer"),
          systemImage: "person.crop.circle",
          url: URL(string: "https://x.com/wiedymi")!
        ),
        AboutLinkRowView(
          title: localized("Discord"),
          systemImage: "bubble.left.and.bubble.right",
          url: URL(string: "https://discord.gg/zemMZtrkSb")!
        ),
        AboutLinkRowView(
          title: localized("Email"),
          systemImage: "envelope",
          url: URL(string: "mailto:vivyshot@vivy.company")!
        ),
      ]
    )
  }

  private func makeAppsSection() -> NSView {
    GroupedFormSectionView(
      headerTitle: localized("Our Apps"),
      rows: [
        AboutLinkRowView(
          title: "VVTerm",
          subtitle: localized("Native SSH terminal and SFTP client for iPhone, iPad, and Mac."),
          assetImage: "VVTermIcon",
          url: URL(string: "https://vvterm.com")!
        ),
      ]
    )
  }
}

@MainActor
private final class MultiTapVersionLabel: NSTextField {
  private let requiredTaps: Int
  private let onTriggered: () -> Void
  private var tapCount = 0
  private var lastTapDate: Date?

  init(text: String, requiredTaps: Int, onTriggered: @escaping () -> Void) {
    self.requiredTaps = requiredTaps
    self.onTriggered = onTriggered
    super.init(frame: .zero)
    isEditable = false
    isSelectable = false
    isBezeled = false
    drawsBackground = false
    stringValue = text
    font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .regular)
    textColor = .secondaryLabelColor
    alignment = .center
    translatesAutoresizingMaskIntoConstraints = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func mouseUp(with event: NSEvent) {
    let now = Date()
    if let last = lastTapDate, now.timeIntervalSince(last) <= 1.2 {
      tapCount += 1
    } else {
      tapCount = 1
    }
    lastTapDate = now
    if tapCount >= requiredTaps {
      tapCount = 0
      lastTapDate = nil
      onTriggered()
    }
  }
}
