import AppKit
import ApplicationServices
import AVFoundation
import Carbon
import CoreGraphics
import CoreMedia
import Darwin
import ImageIO
import QuartzCore
import UniformTypeIdentifiers

private func releaseMappedPixelBuffer(
  _ info: UnsafeMutableRawPointer?,
  _ data: UnsafeRawPointer,
  _: Int
) {
  let mappedSize = Int(bitPattern: info)
  guard mappedSize > 0 else {
    return
  }
  munmap(UnsafeMutableRawPointer(mutating: data), mappedSize)
}

/// Build an mmap-backed BGRA copy off the main thread so ScreenCaptureKit's IOSurface is released
/// immediately and all pixel pages are returned to the OS via `munmap` as soon as the CGImage frees.
private func makeMappedDetachedImageCopy(_ image: CGImage) -> CGImage? {
  let width = image.width
  let height = image.height
  guard width > 0, height > 0 else {
    return nil
  }

  let stride = width * 4
  let byteCount = stride * height
  let pageSize = max(4096, Int(getpagesize()))
  let mappedSize = ((byteCount + pageSize - 1) / pageSize) * pageSize
  guard let mapped = mmap(
    nil,
    mappedSize,
    PROT_READ | PROT_WRITE,
    MAP_PRIVATE | MAP_ANONYMOUS,
    -1,
    0
  ), mapped != MAP_FAILED else {
    return nil
  }

  let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
  let fallbackColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
  let candidateSpaces: [CGColorSpace] = image.colorSpace.map { [$0, fallbackColorSpace] } ?? [fallbackColorSpace]

  var resolvedColorSpace: CGColorSpace?
  for candidateSpace in candidateSpaces {
    if let context = CGContext(
      data: mapped,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: stride,
      space: candidateSpace,
      bitmapInfo: bitmapInfo
    ) {
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      resolvedColorSpace = candidateSpace
      break
    }
  }

  guard let colorSpace = resolvedColorSpace else {
    munmap(mapped, mappedSize)
    return nil
  }

  guard let provider = CGDataProvider(
    dataInfo: UnsafeMutableRawPointer(bitPattern: mappedSize),
    data: mapped,
    size: byteCount,
    releaseData: releaseMappedPixelBuffer
  ) else {
    munmap(mapped, mappedSize)
    return nil
  }

  return CGImage(
    width: width,
    height: height,
    bitsPerComponent: 8,
    bitsPerPixel: 32,
    bytesPerRow: stride,
    space: colorSpace,
    bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
    provider: provider,
    decode: nil,
    shouldInterpolate: false,
    intent: .defaultIntent
  )
}

/// App-facing coordinator for screenshot capture, region selection, and recording startup.
@MainActor
final class CaptureCoordinator: CaptureCoordinating, RecordingStateObserving {
  private let settings: AppSettings
  private let toastPresenter: ToastPresenting
  private let selectionOverlay: RegionSelectionOverlayController
  private let recordingCoordinator: RecordingCoordinator

  weak var recordingStateObserver: (any RecordingStateObserving)? {
    didSet {
      recordingStateObserver?.recordingStateDidChange(isRecording: recordingCoordinator.isRecordingActive)
    }
  }

  private var captureInProgress = false
  private var requestedScreenPermissionThisSession = false
  private var showingScreenPermissionAlert = false

  init(
    settings: AppSettings,
    storeManager: StoreManager,
    proExportTrialStore: ProExportTrialStore,
    statisticsStore: StatisticsStore,
    toastPresenter: ToastPresenting,
    presentPaywall: @escaping () -> Void = {}
  ) {
    self.settings = settings
    self.toastPresenter = toastPresenter
    selectionOverlay = RegionSelectionOverlayController(
      settings: settings,
      storeManager: storeManager,
      statisticsStore: statisticsStore,
      toastPresenter: toastPresenter
    )
    recordingCoordinator = RecordingCoordinator(
      settings: settings,
      storeManager: storeManager,
      proExportTrialStore: proExportTrialStore,
      statisticsStore: statisticsStore,
      toastPresenter: toastPresenter,
      presentPaywall: presentPaywall
    )
    recordingCoordinator.recordingStateObserver = self
  }

  func startRegionCapture() {
    guard !captureInProgress else {
      return
    }

    guard ensureScreenCapturePermission() else {
      return
    }

    guard let screen = activeScreenForCapture() else {
      showCaptureError("No active display found.")
      return
    }
    let screenFrame = screen.frame

    captureInProgress = true
    Task { [weak self] in
      guard let self else {
        return
      }

      do {
        let capturedImage = try await self.captureFrozenImage(in: screenFrame)
        let frozenImage = await Task.detached(priority: .userInitiated) {
          makeMappedDetachedImageCopy(capturedImage)
        }.value ?? capturedImage
        self.selectionOverlay.beginSelection(onScreenFrame: screenFrame, frozenImage: frozenImage) { [weak self] result in
          guard let self else {
            return
          }

          guard let result else {
            self.captureInProgress = false
            return
          }

          Task { [weak self] in
            guard let self else {
              return
            }
            let editingSession = await self.nativeWindowScreenshotSessionIfNeeded(for: result)
            self.selectionOverlay.enterEditing(
              session: editingSession.session,
              selectionRectInScreen: editingSession.selectionRectInScreen,
              initialCaptureType: result.captureType,
              initialCaptureMode: result.captureMode,
              initialWindowID: result.windowID,
              editsWholeImageCapture: editingSession.editsWholeImageCapture,
              recordingController: self.recordingCoordinator,
              delegate: self
            )
          }
        }
      } catch {
        self.captureInProgress = false
        self.showCaptureError("Failed to capture screen: \(error.localizedDescription)")
      }
    }
  }

  private func activeScreenForCapture() -> NSScreen? {
    DisplayCoordinateConversion.activeScreen(containing: NSEvent.mouseLocation)
  }

  private func captureFrozenImage(in rect: CGRect) async throws -> CGImage {
    try await ScreenCaptureSnapshot.captureImage(inCocoaScreenRect: rect)
  }

  private func nativeWindowScreenshotSessionIfNeeded(
    for result: RegionSelectionResult
  ) async -> (session: AnnotationSession?, selectionRectInScreen: CGRect, editsWholeImageCapture: Bool) {
    guard result.captureType == .screenshot,
          result.captureMode == .window,
          let windowID = result.windowID,
          settings.screenshotWindowCaptureStyle != .visibleAreaRectangle
    else {
      return (nil, result.selectionRectInScreen, false)
    }

    let includesShadow = settings.screenshotWindowCaptureStyle == .nativeWithShadow
    do {
      let image = try await ScreenCaptureSnapshot.captureWindowImage(windowID: windowID, includesShadow: includesShadow)
      guard let session = AnnotationSession(image: image) else {
        return (nil, result.selectionRectInScreen, false)
      }
      return (session, result.selectionRectInScreen, true)
    } catch {
      NSLog("[VivyShot] Native window screenshot failed, falling back to rectangle capture: \(error.localizedDescription)")
      return (nil, result.selectionRectInScreen, false)
    }
  }

  private func ensureScreenCapturePermission() -> Bool {
    if ScreenRecordingPermission.isGranted {
      return true
    }

    if !requestedScreenPermissionThisSession {
      requestedScreenPermissionThisSession = true
      _ = ScreenRecordingPermission.requestAccess()
    }

    if ScreenRecordingPermission.isGranted {
      return true
    }

    if showingScreenPermissionAlert {
      return false
    }
    showingScreenPermissionAlert = true
    defer {
      showingScreenPermissionAlert = false
    }

    NSApp.activate(ignoringOtherApps: true)
    let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
      ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
      ?? "VivyShot"

    let alert = NSAlert()
    alert.messageText = "Screen Recording Permission Needed"
    alert.informativeText = "Enable Screen Recording for \(appName) in System Settings > Privacy & Security > Screen Recording."
    alert.alertStyle = .warning
    alert.addButton(withTitle: "Open Settings")
    alert.addButton(withTitle: "Cancel")

    if alert.runModal() == .alertFirstButtonReturn {
      ScreenRecordingPermission.openSystemSettings()
    }

    return false
  }

  private func showCaptureError(_ message: String) {
    if captureInProgress {
      toastPresenter.show(message, duration: 3.0)
    } else {
      NSApp.activate(ignoringOtherApps: true)
      let alert = NSAlert()
      alert.messageText = "Capture Failed"
      alert.informativeText = message
      alert.alertStyle = .critical
      alert.addButton(withTitle: "OK")
      alert.runModal()
    }
  }

  func stopActiveRecordingFromStatusItem() {
    recordingCoordinator.stopRecordingFromStatusBar()
  }

  var isVideoRecordingActive: Bool {
    recordingCoordinator.isRecordingActive
  }

  func recordingStateDidChange(isRecording: Bool) {
    recordingStateObserver?.recordingStateDidChange(isRecording: isRecording)
  }
}

extension CaptureCoordinator: RegionSelectionOverlayEditingDelegate {
  func regionSelectionOverlayWillStartRecordingWebcamCapture(_: RegionSelectionOverlayController) async {
    await selectionOverlay.stopVideoWebcamPreviewForRecordingStart()
  }

  func regionSelectionOverlayDidFinishRecordingFlow(_: RegionSelectionOverlayController) {
    selectionOverlay.closeFlow(animated: false)
    captureInProgress = false
  }

  func regionSelectionOverlay(_: RegionSelectionOverlayController, didFailRecordingWithMessage message: String) {
    showCaptureError(message)
  }

  func regionSelectionOverlayDidFinishEditing(_: RegionSelectionOverlayController) {
    captureInProgress = false
  }
}
