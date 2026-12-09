import AppKit
import Combine

@MainActor
final class UITestHarnessView: NSView {
  private let statusController: StatusItemController
  private let stateLabel = NSTextField(labelWithString: "idle")
  private let actionButton: ClosureButton
  private var cancellable: AnyCancellable?

  init(statusController: StatusItemController) {
    self.statusController = statusController
    self.actionButton = ClosureButton(title: "Capture Region") { [weak statusController] in
      statusController?.captureOrStopPressed()
    }
    super.init(frame: NSRect(x: 0, y: 0, width: 420, height: 220))

    let titleLabel = AppKitUI.makeLabel("VivyShot UI Test Harness", font: .systemFont(ofSize: 13.5, weight: .semibold))

    stateLabel.font = .monospacedSystemFont(ofSize: 14, weight: .semibold)
    stateLabel.textColor = .labelColor
    stateLabel.translatesAutoresizingMaskIntoConstraints = false
    stateLabel.setAccessibilityElement(true)
    stateLabel.setAccessibilityIdentifier("recordingStateLabel")

    actionButton.setAccessibilityIdentifier("captureStopButton")

    let stack = NSStackView(views: [titleLabel, stateLabel, actionButton])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 14
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
      stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20),
      stack.topAnchor.constraint(equalTo: topAnchor, constant: 20),
    ])

    updateState(isRecording: statusController.isRecordingActive)
    cancellable = statusController.$isRecordingActive
      .receive(on: RunLoop.main)
      .sink { [weak self] isRecording in
        self?.updateState(isRecording: isRecording)
      }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  private func updateState(isRecording: Bool) {
    let text = isRecording ? "recording" : "idle"
    stateLabel.stringValue = text
    stateLabel.setAccessibilityLabel(text)
    stateLabel.setAccessibilityValue(text)
    actionButton.title = isRecording ? "Stop Recording" : "Capture Region"
  }
}
