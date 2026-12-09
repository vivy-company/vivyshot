import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

enum ScreenCaptureSnapshot {
  static func captureImage(inCocoaScreenRect rect: CGRect) async throws -> CGImage {
    guard #available(macOS 15.2, *) else {
      throw NSError(
        domain: "com.vivyshot.capture",
        code: -10,
        userInfo: [NSLocalizedDescriptionKey: "Screen capture requires macOS 15.2 or newer."]
      )
    }

    let captureRect = DisplayCoordinateConversion.cocoaRectToCGDisplayRect(rect)
    if let image = try? await captureDisplayImageUsingContentFilter(cocoaRect: rect, cgCaptureRect: captureRect) {
      return image
    }

    return try await withCheckedThrowingContinuation { continuation in
      SCScreenshotManager.captureImage(in: captureRect) { image, error in
        if let error {
          continuation.resume(throwing: error)
          return
        }

        guard let image else {
          continuation.resume(
            throwing: NSError(
              domain: "com.vivyshot.capture",
              code: -11,
              userInfo: [NSLocalizedDescriptionKey: "No image returned by ScreenCaptureKit."]
            )
          )
          return
        }

        continuation.resume(returning: image)
      }
    }
  }

  @available(macOS 15.2, *)
  private static func captureDisplayImageUsingContentFilter(
    cocoaRect: CGRect,
    cgCaptureRect: CGRect
  ) async throws -> CGImage? {
    let targetDisplay: (displayID: CGDirectDisplayID, scale: CGFloat)? = await MainActor.run {
      let center = CGPoint(x: cocoaRect.midX, y: cocoaRect.midY)
      guard let screen = DisplayCoordinateConversion.activeScreen(containing: center),
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      else {
        return nil
      }
      return (CGDirectDisplayID(number.uint32Value), max(1.0, screen.backingScaleFactor))
    }
    guard let targetDisplay else {
      return nil
    }

    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    guard let display = content.displays.first(where: { $0.displayID == targetDisplay.displayID }) else {
      return nil
    }

    let sourceRect = cgCaptureRect
      .intersection(display.frame)
      .offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
      .integral
    guard !sourceRect.isNull, sourceRect.width >= 2, sourceRect.height >= 2 else {
      return nil
    }

    let filter = SCContentFilter(display: display, excludingWindows: [])
    let configuration = SCStreamConfiguration()
    configuration.sourceRect = sourceRect
    configuration.width = max(2, Int((sourceRect.width * targetDisplay.scale).rounded()))
    configuration.height = max(2, Int((sourceRect.height * targetDisplay.scale).rounded()))
    configuration.showsCursor = false
    configuration.pixelFormat = kCVPixelFormatType_32BGRA

    return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
  }

  static func captureWindowImage(windowID: CGWindowID, includesShadow: Bool) async throws -> CGImage {
    guard #available(macOS 15.2, *) else {
      throw NSError(
        domain: "com.vivyshot.capture",
        code: -10,
        userInfo: [NSLocalizedDescriptionKey: "Screen capture requires macOS 15.2 or newer."]
      )
    }

    let content = try await SCShareableContent.current
    guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
      throw NSError(
        domain: "com.vivyshot.capture",
        code: -12,
        userInfo: [NSLocalizedDescriptionKey: "Selected window is no longer available."]
      )
    }

    let filter = SCContentFilter(desktopIndependentWindow: window)
    let configuration = SCStreamConfiguration()
    configuration.showsCursor = false
    configuration.ignoreShadowsSingleWindow = !includesShadow
    let scale = CGFloat(filter.pointPixelScale)
    configuration.width = max(2, Int((filter.contentRect.width * scale).rounded()))
    configuration.height = max(2, Int((filter.contentRect.height * scale).rounded()))

    return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
  }

  static func captureImageIfAvailable(
    inCocoaScreenRect rect: CGRect,
    requiresPermission: Bool = false
  ) async -> CGImage? {
    guard #available(macOS 15.2, *) else {
      return nil
    }
    if requiresPermission, !ScreenRecordingPermission.isGranted {
      return nil
    }
    return try? await captureImage(inCocoaScreenRect: rect)
  }
}
