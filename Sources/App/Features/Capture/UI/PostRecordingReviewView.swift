import AppKit
import Combine

@MainActor
final class PostRecordingActionView: NSView {
  private let project: PostRecordingProject
  private let reviewState: PostRecordingReviewState
  private let playbackState = PostRecordingPreviewPlaybackState()

  private var playerPreview: PostRecordingPlayerPreviewView?
  private var overlayLayer: PostRecordingOverlayPreviewLayerView?
  private var cancellables: Set<AnyCancellable> = []

  init(
    project: PostRecordingProject,
    reviewState: PostRecordingReviewState,
    thumbnail: NSImage?
  ) {
    self.project = project
    self.reviewState = reviewState
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor.black.cgColor

    if FileManager.default.fileExists(atPath: project.inputURL.path) {
      let videoStage = NSView()
      videoStage.translatesAutoresizingMaskIntoConstraints = false
      videoStage.wantsLayer = true
      videoStage.layer?.backgroundColor = NSColor.black.cgColor

      let playerView = PostRecordingPlayerPreviewView(
        url: project.inputURL,
        playbackState: playbackState,
        isMuted: !reviewState.editState.isOutputAudioEnabled
      )
      self.playerPreview = playerView

      let overlayView = PostRecordingOverlayPreviewLayerView(
        project: project,
        playbackState: playbackState
      )
      self.overlayLayer = overlayView

      videoStage.addSubview(playerView)
      videoStage.addSubview(overlayView)

      let controlsView = PostRecordingPlaybackControlsView(
        reviewState: reviewState,
        playbackState: playbackState
      )

      addSubview(videoStage)
      addSubview(controlsView)

      NSLayoutConstraint.activate([
        videoStage.leadingAnchor.constraint(equalTo: leadingAnchor),
        videoStage.trailingAnchor.constraint(equalTo: trailingAnchor),
        videoStage.topAnchor.constraint(equalTo: topAnchor),
        videoStage.bottomAnchor.constraint(equalTo: controlsView.topAnchor),

        playerView.leadingAnchor.constraint(equalTo: videoStage.leadingAnchor),
        playerView.trailingAnchor.constraint(equalTo: videoStage.trailingAnchor),
        playerView.topAnchor.constraint(equalTo: videoStage.topAnchor),
        playerView.bottomAnchor.constraint(equalTo: videoStage.bottomAnchor),

        overlayView.leadingAnchor.constraint(equalTo: videoStage.leadingAnchor),
        overlayView.trailingAnchor.constraint(equalTo: videoStage.trailingAnchor),
        overlayView.topAnchor.constraint(equalTo: videoStage.topAnchor),
        overlayView.bottomAnchor.constraint(equalTo: videoStage.bottomAnchor),

        controlsView.leadingAnchor.constraint(equalTo: leadingAnchor),
        controlsView.trailingAnchor.constraint(equalTo: trailingAnchor),
        controlsView.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])

      playbackState.configure(
        durationSeconds: project.durationSeconds,
        exportState: reviewState.exportState()
      )

      reviewState.$editState
        .receive(on: RunLoop.main)
        .sink { [weak self] newValue in
          guard let self else { return }
          self.playerPreview?.updateMuted(!newValue.isOutputAudioEnabled)
          self.playbackState.configure(
            durationSeconds: self.project.durationSeconds,
            exportState: newValue.exportState
          )
        }
        .store(in: &cancellables)
    } else if let thumbnail {
      let imageView = NSImageView(image: thumbnail)
      imageView.imageScaling = .scaleProportionallyUpOrDown
      imageView.translatesAutoresizingMaskIntoConstraints = false
      addSubview(imageView)
      NSLayoutConstraint.activate([
        imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
        imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
        imageView.topAnchor.constraint(equalTo: topAnchor),
        imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    } else {
      let icon = AppKitUI.makeSymbolImageView(
        "film",
        pointSize: 34,
        weight: .semibold,
        tintColor: NSColor.white.withAlphaComponent(0.7)
      )
      addSubview(icon)
      NSLayoutConstraint.activate([
        icon.centerXAnchor.constraint(equalTo: centerXAnchor),
        icon.centerYAnchor.constraint(equalTo: centerYAnchor),
      ])
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  func tearDown() {
    playerPreview?.tearDown()
    overlayLayer?.tearDown()
  }
}
