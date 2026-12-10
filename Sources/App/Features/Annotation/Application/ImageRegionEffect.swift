import CoreGraphics
import CoreImage
import Foundation

enum ImageRegionEffect {
  private static let pixelateBlockSize = 12
  private static let blurRadius = 4
  private static let context = CIContext(options: [
    .cacheIntermediates: false,
  ])

  struct FilteredPatch {
    let image: CGImage
    let topLeftImageRect: CGRect
  }

  static func pixelate(_ image: CGImage, rect: CGRect) -> CGImage? {
    apply(to: image, rect: rect) { input, region in
      input
        .cropped(to: region)
        .applyingFilter("CIPixellate", parameters: [
          kCIInputScaleKey: pixelateBlockSize,
          kCIInputCenterKey: CIVector(x: region.midX, y: region.midY)
        ])
        .cropped(to: region)
    }
  }

  static func blur(_ image: CGImage, rect: CGRect) -> CGImage? {
    apply(to: image, rect: rect) { input, region in
      let sample = region
        .insetBy(dx: -CGFloat(blurRadius), dy: -CGFloat(blurRadius))
        .intersection(input.extent)

      return input
        .cropped(to: sample)
        .clampedToExtent()
        .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blurRadius])
        .cropped(to: region)
    }
  }

  /// Crops and filters only the affected dirty rectangle instead of allocating a full-image output.
  static func pixelatePatch(_ image: CGImage, rect: CGRect) -> FilteredPatch? {
    let fullRect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    let topLeftRect = integralTopLeftRect(rect).intersection(fullRect)
    guard !topLeftRect.isNull, !topLeftRect.isEmpty,
          let cropped = image.cropping(to: topLeftRect)
    else {
      return nil
    }

    let patchImage: CGImage? = autoreleasepool {
      let input = CIImage(cgImage: cropped)
      let extent = input.extent
      let filtered = input
        .clampedToExtent()
        .applyingFilter("CIPixellate", parameters: [
          kCIInputScaleKey: pixelateBlockSize,
          kCIInputCenterKey: CIVector(x: extent.minX, y: extent.minY)
        ])
        .cropped(to: extent)
      return context.createCGImage(filtered, from: extent)
    }
    guard let patchImage else { return nil }
    return FilteredPatch(image: patchImage, topLeftImageRect: topLeftRect)
  }

  /// Crops only the affected dirty rectangle (+ blur margin) and filters it without full-image allocation.
  static func blurPatch(_ image: CGImage, rect: CGRect) -> FilteredPatch? {
    let fullRect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    let topLeftRect = integralTopLeftRect(rect).intersection(fullRect)
    guard !topLeftRect.isNull, !topLeftRect.isEmpty else {
      return nil
    }

    let sampleTopLeft = topLeftRect
      .insetBy(dx: -CGFloat(blurRadius), dy: -CGFloat(blurRadius))
      .intersection(fullRect)
    guard !sampleTopLeft.isNull, !sampleTopLeft.isEmpty,
          let cropped = image.cropping(to: sampleTopLeft)
    else {
      return nil
    }

    let localTargetRect = CGRect(
      x: topLeftRect.minX - sampleTopLeft.minX,
      y: sampleTopLeft.maxY - topLeftRect.maxY,
      width: topLeftRect.width,
      height: topLeftRect.height
    )

    let patchImage: CGImage? = autoreleasepool {
      let input = CIImage(cgImage: cropped)
      let filtered = input
        .clampedToExtent()
        .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blurRadius])
        .cropped(to: localTargetRect)
      return context.createCGImage(filtered, from: localTargetRect)
    }
    guard let patchImage else { return nil }
    return FilteredPatch(image: patchImage, topLeftImageRect: topLeftRect)
  }

  private static func apply(
    to image: CGImage,
    rect: CGRect,
    effect: (CIImage, CGRect) -> CIImage?
  ) -> CGImage? {
    autoreleasepool {
      let input = CIImage(cgImage: image)
      let region = coreImageRect(fromTopLeftImageRect: rect, imageHeight: image.height).intersection(input.extent)
      guard !region.isNull, !region.isEmpty, let filteredRegion = effect(input, region) else {
        return nil
      }

      let output = filteredRegion.composited(over: input)
      return context.createCGImage(output, from: input.extent)
    }
  }

  private static func integralTopLeftRect(_ rect: CGRect) -> CGRect {
    let standardized = rect.standardized
    let minX = standardized.minX.rounded(.down)
    let minY = standardized.minY.rounded(.down)
    let maxX = standardized.maxX.rounded(.up)
    let maxY = standardized.maxY.rounded(.up)
    return CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
  }

  private static func coreImageRect(fromTopLeftImageRect rect: CGRect, imageHeight: Int) -> CGRect {
    let standardized = rect.standardized
    return CGRect(
      x: standardized.minX.rounded(.down),
      y: CGFloat(imageHeight) - standardized.maxY.rounded(.up),
      width: standardized.width.rounded(.up),
      height: standardized.height.rounded(.up)
    )
  }
}
