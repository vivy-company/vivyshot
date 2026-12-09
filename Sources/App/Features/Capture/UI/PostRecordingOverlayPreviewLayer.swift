import AppKit
import Combine

@MainActor
final class PostRecordingOverlayPreviewLayerView: NSView {
  private let project: PostRecordingProject
  private let playbackState: PostRecordingPreviewPlaybackState

  private var webcamView: PostRecordingWebcamOverlayPreviewView?
  private var keystrokeViews: [KeystrokeOverlayGlassCapsuleView] = []
  private var clickOverlayView = PostRecordingMouseClicksCanvasView()
  private var cancellables: Set<AnyCancellable> = []

  init(project: PostRecordingProject, playbackState: PostRecordingPreviewPlaybackState) {
    self.project = project
    self.playbackState = playbackState
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.backgroundColor = NSColor.clear.cgColor

    clickOverlayView.translatesAutoresizingMaskIntoConstraints = true
    addSubview(clickOverlayView)

    playbackState.$currentSeconds
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.updateOverlays()
      }
      .store(in: &cancellables)

    playbackState.$isPlaying
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.updateOverlays()
      }
      .store(in: &cancellables)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override func layout() {
    super.layout()
    clickOverlayView.frame = bounds
    updateOverlays()
  }

  func tearDown() {
    webcamView?.tearDown()
    webcamView?.removeFromSuperview()
    webcamView = nil
    for view in keystrokeViews {
      view.removeFromSuperview()
    }
    keystrokeViews.removeAll()
  }

  private func updateOverlays() {
    guard bounds.width > 0, bounds.height > 0 else { return }

    let videoRect = aspectFitVideoRect(in: bounds.size)
    let renderPlan = project.videoProject.renderPlan(
      timeSeconds: playbackState.currentSeconds,
      renderSize: videoRect.size,
      target: .preview
    )
    let items = renderPlan?.items ?? []

    var sawWebcam = false
    var activeKeystrokeCount = 0
    var activeClicks: [PostRecordingMouseClickDrawItem] = []

    for item in items {
      let itemRect = cocoaRect(for: item.rect, videoRect: videoRect)
      switch item.kind {
      case .webcam:
        if !project.overlaysBurnedIn, let webcamURL = project.webcamURL {
          sawWebcam = true
          let view: PostRecordingWebcamOverlayPreviewView
          if let existing = webcamView {
            view = existing
          } else {
            let created = PostRecordingWebcamOverlayPreviewView(frame: itemRect)
            created.translatesAutoresizingMaskIntoConstraints = true
            addSubview(created, positioned: .below, relativeTo: clickOverlayView)
            webcamView = created
            view = created
          }
          view.isHidden = false
          view.frame = itemRect
          let shape = WebcamShape(rawValue: Int(item.webcamShapeCode)) ?? .roundedRect
          view.configure(
            url: webcamURL,
            seconds: playbackState.currentSeconds + project.webcamTimeOffsetSeconds,
            isPlaying: playbackState.isPlaying,
            shape: shape
          )
        }

      case .keystroke:
        if !project.overlaysBurnedIn {
          let style = KeystrokeStyle(rawValue: Int(item.keystrokeStyleCode)) ?? .compact
          let size = KeystrokeSize(rawValue: Int(item.keystrokeSizeCode)) ?? .medium
          let text = item.text.isEmpty ? "⌘K" : item.text
          let view: KeystrokeOverlayGlassCapsuleView
          if activeKeystrokeCount < keystrokeViews.count {
            view = keystrokeViews[activeKeystrokeCount]
            view.text = text
            view.style = style
            view.size = size
          } else {
            let created = KeystrokeOverlayGlassCapsuleView(
              text: text,
              style: style,
              size: size,
              showsResizeGrip: false
            )
            created.translatesAutoresizingMaskIntoConstraints = true
            addSubview(created, positioned: .below, relativeTo: clickOverlayView)
            keystrokeViews.append(created)
            view = created
          }
          view.isHidden = false
          view.frame = itemRect
          activeKeystrokeCount += 1
        }

      case .mouseClick:
        let style = MouseClickHighlightStyle(rawValue: Int(item.mouseClickStyleCode)) ?? .ripple
        activeClicks.append(PostRecordingMouseClickDrawItem(
          rect: itemRect,
          style: style,
          button: item.mouseClickButtonCode,
          opacity: item.opacity
        ))
      }
    }

    if !sawWebcam {
      webcamView?.isHidden = true
    }

    for idx in activeKeystrokeCount..<keystrokeViews.count {
      keystrokeViews[idx].isHidden = true
    }

    clickOverlayView.items = activeClicks
  }

  private func aspectFitVideoRect(in container: CGSize) -> CGRect {
    let source = project.videoSize ?? container
    guard container.width > 0, container.height > 0, source.width > 0, source.height > 0 else {
      return CGRect(origin: .zero, size: container)
    }

    let scale = min(container.width / source.width, container.height / source.height)
    let size = CGSize(width: source.width * scale, height: source.height * scale)
    return CGRect(
      x: (container.width - size.width) * 0.5,
      y: (container.height - size.height) * 0.5,
      width: size.width,
      height: size.height
    )
  }

  /// Convert bottom-left-origin renderRect within videoRect directly to Cocoa view coordinates (also bottom-left origin).
  private func cocoaRect(for renderRect: CGRect, videoRect: CGRect) -> CGRect {
    CGRect(
      x: videoRect.minX + renderRect.minX,
      y: videoRect.minY + renderRect.minY,
      width: renderRect.width,
      height: renderRect.height
    ).integral
  }
}

private struct PostRecordingMouseClickDrawItem {
  let rect: CGRect
  let style: MouseClickHighlightStyle
  let button: UInt8
  let opacity: CGFloat
}

private final class PostRecordingMouseClicksCanvasView: NSView {
  var items: [PostRecordingMouseClickDrawItem] = [] {
    didSet { needsDisplay = true }
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    guard !items.isEmpty else { return }

    for item in items {
      let rect = item.rect
      let side = min(rect.width, rect.height)
      guard side > 0 else { continue }
      let lineWidth = max(1.4, side * 0.055)
      let color = clickColor(for: item.button)
      let alpha = item.opacity

      switch item.style {
      case .system:
        color.withAlphaComponent(0.26 * alpha).setFill()
        NSBezierPath(ovalIn: rect).fill()

        let strokeRect = rect.insetBy(dx: lineWidth, dy: lineWidth)
        let strokePath = NSBezierPath(ovalIn: strokeRect)
        strokePath.lineWidth = max(1.5, lineWidth * 0.65)
        NSColor.white.withAlphaComponent(0.78 * alpha).setStroke()
        strokePath.stroke()

        let dotSide = max(4, side * 0.18)
        let dotRect = CGRect(x: rect.midX - dotSide * 0.5, y: rect.midY - dotSide * 0.5, width: dotSide, height: dotSide)
        NSColor.white.withAlphaComponent(0.92 * alpha).setFill()
        NSBezierPath(ovalIn: dotRect).fill()

      case .ripple:
        let outer = NSBezierPath(ovalIn: rect.insetBy(dx: lineWidth * 0.5, dy: lineWidth * 0.5))
        outer.lineWidth = lineWidth
        color.withAlphaComponent(0.92 * alpha).setStroke()
        outer.stroke()

        let inner = NSBezierPath(ovalIn: rect.insetBy(dx: lineWidth * 1.35, dy: lineWidth * 1.35))
        inner.lineWidth = max(1, lineWidth * 0.42)
        NSColor.white.withAlphaComponent(0.52 * alpha).setStroke()
        inner.stroke()

      case .pulse:
        color.withAlphaComponent(0.44 * alpha).setFill()
        NSBezierPath(ovalIn: rect).fill()

        let strokePath = NSBezierPath(ovalIn: rect.insetBy(dx: lineWidth * 1.25, dy: lineWidth * 1.25))
        strokePath.lineWidth = max(1.5, lineWidth * 0.70)
        NSColor.white.withAlphaComponent(0.82 * alpha).setStroke()
        strokePath.stroke()

        let dotSide = max(4, side * 0.24)
        let dotRect = CGRect(x: rect.midX - dotSide * 0.5, y: rect.midY - dotSide * 0.5, width: dotSide, height: dotSide)
        NSColor.white.withAlphaComponent(0.88 * alpha).setFill()
        NSBezierPath(ovalIn: dotRect).fill()

      case .spotlight:
        if let gradient = NSGradient(
          colorsAndLocations:
            (color.withAlphaComponent(0.48 * alpha), 0.0),
            (color.withAlphaComponent(0.16 * alpha), 0.5),
            (NSColor.clear, 1.0)
        ) {
          gradient.draw(in: NSBezierPath(ovalIn: rect), relativeCenterPosition: .zero)
        }
        let dotSide = max(3, side * 0.10)
        let dotRect = CGRect(x: rect.midX - dotSide * 0.5, y: rect.midY - dotSide * 0.5, width: dotSide, height: dotSide)
        NSColor.white.withAlphaComponent(0.68 * alpha).setFill()
        NSBezierPath(ovalIn: dotRect).fill()
      }
    }
  }

  private func clickColor(for button: UInt8) -> NSColor {
    switch button {
    case 1:
      return .systemOrange
    case 2:
      return .systemMint
    default:
      return .controlAccentColor
    }
  }
}
