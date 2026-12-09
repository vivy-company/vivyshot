import AppKit
import Foundation

@MainActor
final class RecordingKeystrokeOverlayView: RecordingDraggableOverlayView {
  private let capsuleView: KeystrokeOverlayGlassCapsuleView
  private var currentToken = "⌘K"
  private var restoreTimer: Timer?

  override var allowsResizing: Bool { true }
  override var minimumFrameSize: CGSize { CGSize(width: 112, height: 42) }

  init(
    normalizedFrame: CGRect,
    style: KeystrokeStyle,
    size: KeystrokeSize
  ) {
    capsuleView = KeystrokeOverlayGlassCapsuleView(
      text: "⌘K",
      style: style,
      size: size,
      showsResizeGrip: true
    )
    super.init(normalizedFrame: normalizedFrame)
    layer?.masksToBounds = false
    capsuleView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(capsuleView)
  }

  func showToken(_ token: String) {
    currentToken = token.isEmpty ? "Key" : token
    capsuleView.text = currentToken
    restoreTimer?.invalidate()
    restoreTimer = Timer.scheduledTimer(withTimeInterval: 1.35, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.currentToken = "⌘K"
        self?.capsuleView.text = "⌘K"
      }
    }
  }

  override func layout() {
    super.layout()
    capsuleView.frame = bounds
  }
}
