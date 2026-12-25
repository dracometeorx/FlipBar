import AppKit
import CoreGraphics
import ScreenCaptureKit

enum ScreenCaptureAccess {
  static func granted() -> Bool {
    CGPreflightScreenCaptureAccess()
  }

  static func request() {
    if !CGRequestScreenCaptureAccess(),
      let url = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    {
      NSWorkspace.shared.open(url)
    }
  }
}

enum LiveIconCapture {
  static func capture(items: [Extra]) async -> [String: NSImage] {
    guard ScreenCaptureAccess.granted(), !items.isEmpty else { return [:] }
    let candidates = items.filter { $0.frame != nil }
    guard !candidates.isEmpty else { return [:] }

    do {
      let content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: true)
      let screenScales = await MainActor.run { () -> [CGDirectDisplayID: CGFloat] in
        var map: [CGDirectDisplayID: CGFloat] = [:]
        for screen in NSScreen.screens {
          if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
            as? NSNumber
          {
            map[CGDirectDisplayID(number.uint32Value)] = screen.backingScaleFactor
          }
        }
        return map
      }

      var result: [String: NSImage] = [:]
      for display in content.displays {
        let displayFrame = display.frame
        let matched = candidates.filter { item in
          guard let f = item.frame else { return false }
          return MenuBarCrop.isValidMenuBarFrame(f, displayFrame: displayFrame)
        }
        guard !matched.isEmpty else { continue }

        let scale =
          screenScales[display.displayID]
          ?? max(1, CGFloat(display.width) / max(1, displayFrame.width))
        let maxBottom = matched.compactMap { $0.frame?.maxY }.max() ?? (displayFrame.minY + 38)
        let stripHeight = min(64, max(44, maxBottom - displayFrame.minY + 4))

        let config = SCStreamConfiguration()
        config.sourceRect = CGRect(
          x: 0, y: 0, width: displayFrame.width, height: stripHeight)
        config.width = max(1, Int(round(displayFrame.width * scale)))
        config.height = max(1, Int(round(stripHeight * scale)))
        config.showsCursor = false
        config.capturesAudio = false

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let strip = try await SCScreenshotManager.captureImage(
          contentFilter: filter, configuration: config)

        for item in matched {
          guard let itemFrame = item.frame,
            let pxRect = MenuBarCrop.pixelCropRect(
              itemFrame: itemFrame,
              displayFrame: displayFrame,
              stripWidthPx: strip.width,
              stripHeightPx: strip.height,
              scale: scale
            ),
            let cropped = strip.cropping(to: pxRect)
          else { continue }

          let image = NSImage(
            cgImage: cropped,
            size: NSSize(width: pxRect.width / scale, height: pxRect.height / scale)
          )
          result[item.iconKey] = image
          result[item.fallbackIconKey] = image
        }
      }
      return result
    } catch {
      return [:]
    }
  }
}
