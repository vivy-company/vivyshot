import AppKit
import AVFoundation
import CoreGraphics
import CoreMedia
import VideoToolbox

/// Decodes video frames sequentially via `AVAssetReader` to avoid per-frame GOP random-access seeks.
final class SequentialVideoFrameReader {
  private let reader: AVAssetReader
  private let output: AVAssetReaderTrackOutput
  private let preferredTransform: CGAffineTransform
  private var currentImage: CGImage?
  private var currentTimeSeconds: Double = -.infinity
  private var nextSample: (timeSeconds: Double, buffer: CMSampleBuffer)?
  private var finished = false

  private init(
    reader: AVAssetReader,
    output: AVAssetReaderTrackOutput,
    preferredTransform: CGAffineTransform
  ) {
    self.reader = reader
    self.output = output
    self.preferredTransform = preferredTransform
  }

  deinit {
    reader.cancelReading()
  }

  static func open(url: URL, timeRange: CMTimeRange? = nil) async -> SequentialVideoFrameReader? {
    let asset = AVURLAsset(url: url)
    guard let track = try? await asset.loadTracks(withMediaType: .video).first else {
      return nil
    }
    let transform = (try? await track.load(.preferredTransform)) ?? .identity
    guard let reader = try? AVAssetReader(asset: asset) else {
      return nil
    }
    if let timeRange {
      reader.timeRange = timeRange
    }
    let outputSettings: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    ]
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else {
      return nil
    }
    reader.add(output)
    guard reader.startReading() else {
      return nil
    }
    return SequentialVideoFrameReader(reader: reader, output: output, preferredTransform: transform)
  }

  func image(atSeconds targetSeconds: Double) -> CGImage? {
    let tolerance = 0.002
    while !finished {
      if nextSample == nil {
        guard let sample = output.copyNextSampleBuffer() else {
          finished = true
          break
        }
        let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
        nextSample = (pts.isFinite ? pts : currentTimeSeconds, sample)
      }

      guard let pending = nextSample else {
        break
      }

      if currentImage == nil || pending.timeSeconds <= targetSeconds + tolerance {
        nextSample = nil
        if let pixelBuffer = CMSampleBufferGetImageBuffer(pending.buffer) {
          var created: CGImage?
          VTCreateCGImageFromCVPixelBuffer(pixelBuffer, options: nil, imageOut: &created)
          if let created {
            currentImage = applyPreferredTransformIfNeeded(created)
            currentTimeSeconds = pending.timeSeconds
          }
        }
      } else {
        break
      }
    }
    return currentImage
  }

  func close() {
    nextSample = nil
    currentImage = nil
    finished = true
    reader.cancelReading()
  }

  private func applyPreferredTransformIfNeeded(_ image: CGImage) -> CGImage {
    guard !preferredTransform.isIdentity else {
      return image
    }
    let sourceRect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    let transformedRect = sourceRect.applying(preferredTransform)
    let width = max(2, Int(abs(transformedRect.width).rounded()))
    let height = max(2, Int(abs(transformedRect.height).rounded()))
    let colorSpace = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
    guard let context = CGContext(
      data: nil,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: width * 4,
      space: colorSpace,
      bitmapInfo: bitmapInfo
    ) else {
      return image
    }
    var transform = preferredTransform
    transform.tx -= transformedRect.origin.x
    transform.ty -= transformedRect.origin.y
    context.concatenate(transform)
    context.draw(image, in: sourceRect)
    return context.makeImage() ?? image
  }
}

enum PostRecordingCompositor {
  static func makeFrameImage(
    time: CMTime,
    seconds: Double,
    renderSize: CGSize,
    screenReader: SequentialVideoFrameReader?,
    webcamReader: SequentialVideoFrameReader?,
    screenGenerator: AVAssetImageGenerator,
    webcamGenerator: AVAssetImageGenerator?,
    project: PostRecordingProject
  ) async throws -> CGImage {
    let colorSpace = VideoRecordingColorPolicy.cgColorSpace(for: .h264)
    let width = max(2, Int(renderSize.width.rounded()))
    let height = max(2, Int(renderSize.height.rounded()))
    let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
    guard let context = CGContext(
      data: nil,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: width * 4,
      space: colorSpace,
      bitmapInfo: bitmapInfo
    ) else {
      throw exportError("Unable to create GIF frame context.")
    }
    try await drawFrame(
      context: context,
      time: time,
      seconds: seconds,
      renderSize: CGSize(width: width, height: height),
      screenReader: screenReader,
      webcamReader: webcamReader,
      screenGenerator: screenGenerator,
      webcamGenerator: webcamGenerator,
      project: project
    )
    guard let image = context.makeImage() else {
      throw exportError("Unable to create GIF frame image.")
    }
    return image
  }

  static func renderFrame(
    into pixelBuffer: CVPixelBuffer,
    time: CMTime,
    seconds: Double,
    renderSize: CGSize,
    screenReader: SequentialVideoFrameReader?,
    webcamReader: SequentialVideoFrameReader?,
    screenGenerator: AVAssetImageGenerator,
    webcamGenerator: AVAssetImageGenerator?,
    project: PostRecordingProject
  ) async throws {
    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
    guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
      throw exportError("Unable to access video frame buffer.")
    }
    let width = CVPixelBufferGetWidth(pixelBuffer)
    let height = CVPixelBufferGetHeight(pixelBuffer)
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
    let colorSpace = VideoRecordingColorPolicy.cgColorSpace(for: .h264)
    let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
    guard let context = CGContext(
      data: baseAddress,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: bytesPerRow,
      space: colorSpace,
      bitmapInfo: bitmapInfo
    ) else {
      throw exportError("Unable to create video frame context.")
    }
    try await drawFrame(
      context: context,
      time: time,
      seconds: seconds,
      renderSize: renderSize,
      screenReader: screenReader,
      webcamReader: webcamReader,
      screenGenerator: screenGenerator,
      webcamGenerator: webcamGenerator,
      project: project
    )
  }

  private static func drawFrame(
    context: CGContext,
    time: CMTime,
    seconds: Double,
    renderSize: CGSize,
    screenReader: SequentialVideoFrameReader?,
    webcamReader: SequentialVideoFrameReader?,
    screenGenerator: AVAssetImageGenerator,
    webcamGenerator: AVAssetImageGenerator?,
    project: PostRecordingProject
  ) async throws {
    let renderRect = CGRect(origin: .zero, size: renderSize)
    context.setFillColor(NSColor.black.cgColor)
    context.fill(renderRect)
    context.interpolationQuality = .high

    let screenImage: CGImage
    if let sequentialImage = screenReader?.image(atSeconds: seconds) {
      screenImage = sequentialImage
    } else {
      nonisolated(unsafe) let unsafeScreenGenerator = screenGenerator
      let (generatedImage, _) = try await unsafeScreenGenerator.image(at: time)
      screenImage = generatedImage
    }
    context.draw(screenImage, in: renderRect)

    let renderPlan = project.videoProject.renderPlan(
      timeSeconds: seconds,
      renderSize: renderSize,
      target: .export
    )
    var cachedWebcamImage: CGImage?
    let webcamSeconds = max(0, seconds + project.webcamTimeOffsetSeconds)
    let webcamTime = CMTime(
      seconds: webcamSeconds,
      preferredTimescale: 600
    )

    for item in renderPlan?.items ?? [] {
      switch item.kind {
      case .webcam:
        guard !project.overlaysBurnedIn else {
          continue
        }
        guard webcamReader != nil || webcamGenerator != nil else {
          continue
        }
        if cachedWebcamImage == nil {
          if let sequentialWebcam = webcamReader?.image(atSeconds: webcamSeconds) {
            cachedWebcamImage = sequentialWebcam
          } else if let webcamGenerator {
            do {
              nonisolated(unsafe) let unsafeWebcamGenerator = webcamGenerator
              let (webcamImage, _) = try await unsafeWebcamGenerator.image(at: webcamTime)
              cachedWebcamImage = webcamImage
            } catch {
              // If the webcam file ends before the screen recording, keep the screen frame instead of failing the whole export.
              continue
            }
          }
        }
        if let cachedWebcamImage {
          drawWebcamOverlay(
            image: cachedWebcamImage,
            context: context,
            renderSize: renderSize,
            item: item
          )
        }
      case .keystroke:
        guard !project.overlaysBurnedIn else {
          continue
        }
        drawKeystrokeOverlay(
          context: context,
          renderSize: renderSize,
          item: item
        )
      case .mouseClick:
        drawMouseClickOverlay(
          context: context,
          item: item
        )
      }
    }
  }

  private static func exportError(_ message: String) -> NSError {
    NSError(domain: "VivyShot.Export", code: -200, userInfo: [NSLocalizedDescriptionKey: message])
  }
}
