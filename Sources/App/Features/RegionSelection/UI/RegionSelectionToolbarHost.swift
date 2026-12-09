import AppKit
import QuartzCore

/// Pure AppKit container that swaps active toolbar views with an optional smooth crossfade.
@MainActor
final class RegionSelectionToolbarHostView: NSView {
  private var currentView: NSView?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.backgroundColor = NSColor.clear.cgColor
    layer?.masksToBounds = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override var wantsDefaultClipping: Bool { false }

  override var fittingSize: NSSize {
    guard let currentView else { return .zero }
    currentView.layoutSubtreeIfNeeded()
    return currentView.fittingSize
  }

  override var intrinsicContentSize: NSSize {
    fittingSize
  }

  override func layout() {
    super.layout()
    currentView?.frame = bounds
  }

  func setToolbarView(_ newView: NSView, animated: Bool) {
    let previousView = currentView
    newView.translatesAutoresizingMaskIntoConstraints = true
    newView.wantsLayer = true
    newView.layer?.backgroundColor = NSColor.clear.cgColor
    newView.layer?.masksToBounds = false
    newView.frame = bounds
    currentView = newView

    if animated, let previousView {
      newView.alphaValue = 0
      addSubview(newView)
      NSAnimationContext.runAnimationGroup({ context in
        context.duration = 0.22
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        previousView.animator().alphaValue = 0
        newView.animator().alphaValue = 1
      }, completionHandler: {
        MainActor.assumeIsolated {
          previousView.removeFromSuperview()
        }
      })
    } else {
      previousView?.removeFromSuperview()
      addSubview(newView)
    }

    invalidateIntrinsicContentSize()
    needsLayout = true
  }
}
