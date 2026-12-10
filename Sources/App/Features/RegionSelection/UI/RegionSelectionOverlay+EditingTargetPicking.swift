import AppKit
import ApplicationServices
import QuartzCore

struct CachedWindowPickEntry {
  let screenBounds: CGRect
  let windowID: CGWindowID
  let layer: Int
  let order: Int
  let isFrontmostOwner: Bool
}

@MainActor
extension RegionSelectionView {
  private static let liveWindowPickCacheTTL: CFTimeInterval = 0.25

  func invalidateWindowPickCache() {
    windowPickCacheState = .empty
  }

  private func windowPickEntriesForCurrentMode() -> [CachedWindowPickEntry] {
    let now = CACurrentMediaTime()
    switch (renderPhase, windowPickCacheState) {
    case (.selecting, .frozenSession(let entries)):
      return entries
    case (.editingLiveWindowPick, .liveCached(let entries, let capturedAt))
      where (now - capturedAt) < Self.liveWindowPickCacheTTL:
      return entries
    default:
      break
    }

    let selfPID = ProcessInfo.processInfo.processIdentifier
    guard let windowInfo = CGWindowListCopyWindowInfo(
      [.optionOnScreenOnly, .excludeDesktopElements],
      kCGNullWindowID
    ) as? [[String: Any]]
    else {
      return []
    }

    let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
    var entries: [CachedWindowPickEntry] = []
    entries.reserveCapacity(windowInfo.count)

    for (order, info) in windowInfo.enumerated() {
      guard let ownerPIDNumber = info[kCGWindowOwnerPID as String] as? NSNumber else {
        continue
      }
      guard let windowIDNumber = info[kCGWindowNumber as String] as? NSNumber else {
        continue
      }
      let ownerPID = ownerPIDNumber.int32Value
      let windowID = CGWindowID(windowIDNumber.uint32Value)
      if ownerPID == selfPID {
        continue
      }

      let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
      if layer != 0 {
        continue
      }

      if let ownerName = info[kCGWindowOwnerName as String] as? String,
         ownerName == "Dock" || ownerName == "Window Server"
      {
        continue
      }

      if let onscreen = info[kCGWindowIsOnscreen as String] as? NSNumber, !onscreen.boolValue {
        continue
      }

      if let alpha = info[kCGWindowAlpha as String] as? NSNumber, alpha.doubleValue < 0.05 {
        continue
      }

      guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
            let cgBounds = CGRect(dictionaryRepresentation: boundsDict),
            cgBounds.width >= 40,
            cgBounds.height >= 30
      else {
        continue
      }

      let screenBounds = DisplayCoordinateConversion.cgDisplayRectToCocoaRect(cgBounds)
      let isFrontmostOwner = frontmostPID.map { Int32($0) == ownerPID } ?? false

      entries.append(
        CachedWindowPickEntry(
          screenBounds: screenBounds,
          windowID: windowID,
          layer: layer,
          order: order,
          isFrontmostOwner: isFrontmostOwner
        )
      )
    }

    switch renderPhase {
    case .selecting:
      windowPickCacheState = .frozenSession(entries)
    case .editingLiveWindowPick:
      windowPickCacheState = .liveCached(entries: entries, capturedAt: now)
    case .editingFrozen, .editingLiveScreenPick, .recordingPassThrough, .stitchPassThrough:
      windowPickCacheState = .empty
    }
    return entries
  }

  func captureTargetForWindowPick(at localPoint: CGPoint) -> WindowCaptureTarget? {
    guard let hostWindow = window else {
      return nil
    }
    let screenPoint = CGPoint(
      x: hostWindow.frame.minX + localPoint.x,
      y: hostWindow.frame.minY + localPoint.y
    )

    let entries = windowPickEntriesForCurrentMode()
    struct WindowPickCandidate {
      let rect: CGRect
      let windowID: CGWindowID
      let layer: Int
      let order: Int
      let area: CGFloat
      let isFrontmostOwner: Bool
    }

    var candidates: [WindowPickCandidate] = []
    for entry in entries {
      guard entry.screenBounds.contains(screenPoint) else {
        continue
      }
      let rect = entry.screenBounds
        .offsetBy(dx: -hostWindow.frame.minX, dy: -hostWindow.frame.minY)
        .integral
      let area = max(1, rect.width * rect.height)
      candidates.append(
        WindowPickCandidate(
          rect: rect,
          windowID: entry.windowID,
          layer: entry.layer,
          order: entry.order,
          area: area,
          isFrontmostOwner: entry.isFrontmostOwner
        )
      )
    }

    guard !candidates.isEmpty else {
      return nil
    }

    candidates.sort { lhs, rhs in
      if lhs.isFrontmostOwner != rhs.isFrontmostOwner {
        return lhs.isFrontmostOwner && !rhs.isFrontmostOwner
      }
      if lhs.layer != rhs.layer {
        return lhs.layer < rhs.layer
      }
      if lhs.order != rhs.order {
        return lhs.order < rhs.order
      }
      return lhs.area < rhs.area
    }

    guard let candidate = candidates.first else {
      return nil
    }
    return WindowCaptureTarget(rect: candidate.rect, windowID: candidate.windowID)
  }

  func currentMousePointInView() -> CGPoint? {
    guard let window else {
      return nil
    }
    return convert(window.mouseLocationOutsideOfEventStream, from: nil)
  }

  func localPoint(fromScreenPoint screenPoint: CGPoint) -> CGPoint? {
    guard let hostWindow = window else {
      return nil
    }
    return CGPoint(
      x: screenPoint.x - hostWindow.frame.minX,
      y: screenPoint.y - hostWindow.frame.minY
    )
  }

  func updateWindowCaptureHover(at point: CGPoint?) {
    guard mode == .editing, selectedCaptureMode == .window, windowCapturePickPending, let point else {
      if windowCaptureHoverRect != nil {
        windowCaptureHoverRect = nil
        needsDisplay = true
      }
      return
    }

    let nextHover = captureTargetForWindowPick(at: point)?.rect.standardized.integral
    if nextHover != windowCaptureHoverRect {
      windowCaptureHoverRect = nextHover
      needsDisplay = true
    }
  }

  func smartWindowTargetForInitialSelection(at point: CGPoint) -> WindowCaptureTarget? {
    guard mode == .selecting, settings.captureSmartWindowSelectionEnabled, !smartDragActivated else {
      return nil
    }
    guard !captureTypeHost.frame.contains(point) else {
      return nil
    }
    guard let target = captureTargetForWindowPick(at: point) else {
      return nil
    }
    return WindowCaptureTarget(rect: target.rect.standardized.integral, windowID: target.windowID)
  }

  func updateSmartWindowHover(at point: CGPoint?) {
    guard mode == .selecting, settings.captureSmartWindowSelectionEnabled, !smartDragActivated, let point else {
      if smartWindowHoverRect != nil {
        smartWindowHoverRect = nil
        smartWindowHoverID = nil
        needsLayout = true
        needsDisplay = true
      }
      return
    }

    let target = smartWindowTargetForInitialSelection(at: point)
    let nextHover = target?.rect
    if nextHover != smartWindowHoverRect {
      smartWindowHoverRect = nextHover
      smartWindowHoverID = target?.windowID
      needsLayout = true
      needsDisplay = true
    }
  }

  func updateWindowCaptureHover(atScreenPoint screenPoint: CGPoint?) {
    guard let screenPoint else {
      updateWindowCaptureHover(at: nil)
      return
    }
    updateWindowCaptureHover(at: localPoint(fromScreenPoint: screenPoint))
  }

  func captureTargetForWindowPick(atScreenPoint screenPoint: CGPoint) -> WindowCaptureTarget? {
    guard let localPoint = localPoint(fromScreenPoint: screenPoint) else {
      return nil
    }
    return captureTargetForWindowPick(at: localPoint)
  }

  func syncLiveCaptureTargetPickingState() {
    let targetPickActive = mode == .editing && (windowCapturePickPending || screenCapturePickPending)

    guard let hostWindow = window else {
      return
    }

    // Keep target-pick clicks in the overlay so the underlying app cannot steal keyboard focus.
    hostWindow.ignoresMouseEvents = false

    if targetPickActive {
      if windowCapturePickPending {
        updateWindowCaptureHover(atScreenPoint: NSEvent.mouseLocation)
      } else {
        updateWindowCaptureHover(at: nil)
      }
      applyEditingHoverCursor(at: localPoint(fromScreenPoint: NSEvent.mouseLocation))
      needsLayout = true
      needsDisplay = true
    } else {
      updateWindowCaptureHover(at: nil)
      window?.invalidateCursorRects(for: self)
    }
  }
}
