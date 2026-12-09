import AppKit
import AVFoundation
import AVKit
import CoreMedia

@MainActor
final class PostRecordingWebcamOverlayPreviewView: NSView {
  private let playerLayer = AVPlayerLayer()
  private var player: AVPlayer?
  private var currentURL: URL?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.masksToBounds = true
    layer?.borderWidth = 1
    layer?.borderColor = NSColor.white.withAlphaComponent(0.55).cgColor
    playerLayer.videoGravity = .resizeAspectFill
    layer?.addSublayer(playerLayer)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  deinit {
    let activePlayer = player
    MainActor.assumeIsolated {
      activePlayer?.pause()
    }
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    playerLayer.frame = bounds
    CATransaction.commit()
  }

  func configure(url: URL, seconds: Double, isPlaying: Bool, shape: WebcamShape) {
    if currentURL != url {
      player?.pause()
      let newPlayer = AVPlayer(url: url)
      newPlayer.isMuted = true
      newPlayer.actionAtItemEnd = .pause
      playerLayer.player = newPlayer
      player = newPlayer
      currentURL = url
    }

    let cornerRadius: CGFloat
    switch shape {
    case .circle:
      cornerRadius = min(bounds.width, bounds.height) * 0.5
    case .roundedRect:
      cornerRadius = min(bounds.height * 0.18, 18)
    }
    layer?.cornerRadius = cornerRadius
    layer?.cornerCurve = .continuous

    guard let player else { return }
    let current = CMTimeGetSeconds(player.currentTime())
    if current.isFinite, abs(current - seconds) > (isPlaying ? 0.35 : 0.05) {
      player.seek(
        to: CMTime(seconds: max(0, seconds), preferredTimescale: 600),
        toleranceBefore: .zero,
        toleranceAfter: .zero
      )
    }

    if isPlaying {
      if player.rate == 0 {
        player.play()
      }
    } else {
      player.pause()
    }
  }

  func tearDown() {
    player?.pause()
    playerLayer.player = nil
    player = nil
    currentURL = nil
  }
}

@MainActor
final class PostRecordingPlayerPreviewView: NSView {
  private let playerView = AVPlayerView()
  private var player: AVPlayer?
  private var timeObserver: Any?
  private var currentURL: URL?
  private weak var playbackState: PostRecordingPreviewPlaybackState?

  init(url: URL, playbackState: PostRecordingPreviewPlaybackState, isMuted: Bool) {
    self.playbackState = playbackState
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    playerView.controlsStyle = .none
    playerView.videoGravity = .resizeAspect
    playerView.showsFullScreenToggleButton = false
    playerView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(playerView)

    NSLayoutConstraint.activate([
      playerView.leadingAnchor.constraint(equalTo: leadingAnchor),
      playerView.trailingAnchor.constraint(equalTo: trailingAnchor),
      playerView.topAnchor.constraint(equalTo: topAnchor),
      playerView.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])

    configure(url: url, isMuted: isMuted)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  deinit {
    MainActor.assumeIsolated {
      player?.pause()
      if let timeObserver, let player {
        player.removeTimeObserver(timeObserver)
      }
      playbackState?.detach(player: player)
    }
  }

  func updateMuted(_ isMuted: Bool) {
    player?.isMuted = isMuted
  }

  func tearDown() {
    player?.pause()
    playbackState?.detach(player: player)
    removeTimeObserver()
    playerView.player = nil
    player = nil
    currentURL = nil
  }

  private func configure(url: URL, isMuted: Bool) {
    guard currentURL != url else {
      player?.isMuted = isMuted
      return
    }
    tearDown()
    let newPlayer = AVPlayer(url: url)
    newPlayer.actionAtItemEnd = .pause
    newPlayer.isMuted = isMuted
    playerView.player = newPlayer
    player = newPlayer
    currentURL = url
    playbackState?.attach(player: newPlayer)
    installTimeObserver(on: newPlayer)
  }

  private func installTimeObserver(on player: AVPlayer) {
    removeTimeObserver()
    timeObserver = player.addPeriodicTimeObserver(
      forInterval: CMTime(seconds: 0.05, preferredTimescale: 600),
      queue: .main
    ) { [weak self, weak player] time in
      MainActor.assumeIsolated {
        guard let self, let playbackState = self.playbackState else {
          return
        }
        let seconds = CMTimeGetSeconds(time)
        playbackState.updateFromPlayer(seconds: seconds, isPlaying: (player?.rate ?? 0) != 0)
      }
    }
  }

  private func removeTimeObserver() {
    if let timeObserver, let player {
      player.removeTimeObserver(timeObserver)
    }
    timeObserver = nil
  }
}
