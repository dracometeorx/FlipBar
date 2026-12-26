import AppKit
import CoreGraphics
import QuartzCore
import ScreenCaptureKit

private final class TopOverlayPanel: NSPanel {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

private final class SnapshotView: NSView {
  var image: CGImage? {
    didSet { needsDisplay = true }
  }
  var imageScale: CGFloat = 2.0 {
    didSet { needsDisplay = true }
  }

  override var wantsUpdateLayer: Bool { true }

  override func updateLayer() {
    guard let layer else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.contentsGravity = .resize
    layer.contentsScale = imageScale
    layer.contents = image
    CATransaction.commit()
  }
}

private actor FilterCache {
  private var filters: [CGDirectDisplayID: SCContentFilter] = [:]

  func filter(for displayID: CGDirectDisplayID, forceRefresh: Bool = false) async
    -> SCContentFilter?
  {
    if !forceRefresh, let cached = filters[displayID] {
      return cached
    }
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: true)
      guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
        return nil
      }
      let filter = SCContentFilter(
        display: display, excludingApplications: [], exceptingWindows: [])
      filters[displayID] = filter
      return filter
    } catch {
      return nil
    }
  }

  func invalidate() {
    filters.removeAll()
  }
}

@MainActor final class MenuBarSlideTransition {
  private let panel: TopOverlayPanel
  private let snapshotView = SnapshotView()
  private let filterCache = FilterCache()
  private var screenObserver: NSObjectProtocol?
  private var captureTask: Task<Void, Never>?
  private var fadeWork: DispatchWorkItem?
  private var safetyWork: DispatchWorkItem?
  private var generation: UInt64 = 0

  static func screenCaptureGranted() -> Bool {
    CGPreflightScreenCaptureAccess()
  }

  static func requestScreenCaptureAccess() {
    if !CGRequestScreenCaptureAccess(),
      let url = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    {
      NSWorkspace.shared.open(url)
    }
  }

  init() {
    panel = TopOverlayPanel(
      contentRect: NSRect(x: 0, y: 0, width: 240, height: 33),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    panel.alphaValue = 0

    snapshotView.wantsLayer = true
    snapshotView.layerContentsRedrawPolicy = .onSetNeedsDisplay
    snapshotView.layer?.masksToBounds = true
    panel.contentView = snapshotView

    screenObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      Task { await self.filterCache.invalidate() }
    }
  }

  deinit {
    if let screenObserver {
      NotificationCenter.default.removeObserver(screenObserver)
    }
  }

  func run(
    screen: NSScreen?,
    animate: Bool,
    performSwap: @escaping @MainActor (@escaping @MainActor () -> Void) -> Bool,
    onDissolveStart: @escaping @MainActor () -> Void
  ) {
    captureTask?.cancel()
    fadeWork?.cancel()
    safetyWork?.cancel()
    captureTask = nil
    fadeWork = nil
    safetyWork = nil
    generation &+= 1
    let gen = generation

    // Ensure any previous fading overlay is completely cleared before capturing.
    panel.alphaValue = 0
    panel.orderOut(nil)
    snapshotView.image = nil

    guard animate, Self.screenCaptureGranted(),
      let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first,
      let displayID = (targetScreen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    else {
      let changed = performSwap({})
      if changed { onDissolveStart() }
      return
    }

    let scale = max(1, targetScreen.backingScaleFactor)
    let barHeight = ceil(max(targetScreen.safeAreaInsets.top, NSStatusBar.system.thickness)) + 1
    let localMinX = floor(
      (targetScreen.auxiliaryTopRightArea?.minX ?? targetScreen.frame.midX)
        - targetScreen.frame.minX
    )
    let localMaxX = max(
      localMinX + 120,
      min(targetScreen.frame.width, ceil(targetScreen.frame.width - 170))
    )
    let stripWidth = localMaxX - localMinX
    let sourceRect = CGRect(x: localMinX, y: 0, width: stripWidth, height: barHeight)
    let panelFrame = NSRect(
      x: targetScreen.frame.minX + localMinX,
      y: targetScreen.frame.maxY - barHeight,
      width: stripWidth,
      height: barHeight
    )

    let cache = self.filterCache
    captureTask = Task { @MainActor [weak self] in
      let cgImage = await Self.captureStrip(
        displayID: displayID, sourceRect: sourceRect, scale: scale, cache: cache)
      guard let self, gen == self.generation else { return }

      guard let cgImage else {
        let changed = performSwap({})
        if changed { onDissolveStart() }
        return
      }

      // Mount exact 1:1 Retina snapshot via updateLayer() before ordering front.
      self.panel.setFrame(panelFrame, display: false)
      self.snapshotView.frame = NSRect(origin: .zero, size: panelFrame.size)
      self.snapshotView.imageScale = scale
      self.snapshotView.image = cgImage
      self.snapshotView.displayIfNeeded()
      self.panel.alphaValue = 1.0
      self.panel.orderFrontRegardless()

      // Wait one display frame so WindowServer composites the opaque snapshot before swapping.
      try? await Task.sleep(nanoseconds: 16_000_000)
      guard gen == self.generation else { return }

      var dissolved = false
      let startDissolve: @MainActor (UInt64) -> Void = { [weak self] delayNs in
        guard let self, gen == self.generation, !dissolved else { return }
        dissolved = true
        self.safetyWork?.cancel()
        self.safetyWork = nil
        let work = DispatchWorkItem { [weak self] in
          Task { @MainActor in
            guard let self, gen == self.generation else { return }
            onDissolveStart()
            NSAnimationContext.runAnimationGroup(
              { ctx in
                ctx.duration = 0.20
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                self.panel.animator().alphaValue = 0
              },
              completionHandler: { [weak self] in
                Task { @MainActor in
                  guard let self, gen == self.generation else { return }
                  self.panel.orderOut(nil)
                  self.snapshotView.image = nil
                }
              }
            )
          }
        }
        self.fadeWork = work
        if delayNs == 0 {
          DispatchQueue.main.async(execute: work)
        } else {
          let delaySec = Double(delayNs) / 1_000_000_000.0
          DispatchQueue.main.asyncAfter(deadline: .now() + delaySec, execute: work)
        }
      }

      let changed = performSwap {
        startDissolve(140_000_000)
      }
      if !changed {
        self.hideImmediate()
        return
      }

      // Safety ceiling in case assertion callback is delayed.
      let safety = DispatchWorkItem {
        Task { @MainActor in
          startDissolve(0)
        }
      }
      self.safetyWork = safety
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: safety)
    }
  }

  func hideImmediate() {
    captureTask?.cancel()
    fadeWork?.cancel()
    safetyWork?.cancel()
    captureTask = nil
    fadeWork = nil
    safetyWork = nil
    generation &+= 1
    panel.alphaValue = 0
    panel.orderOut(nil)
    snapshotView.image = nil
  }

  private nonisolated static func captureStrip(
    displayID: CGDirectDisplayID,
    sourceRect: CGRect,
    scale: CGFloat,
    cache: FilterCache
  ) async -> CGImage? {
    let config = SCStreamConfiguration()
    config.sourceRect = sourceRect
    config.width = max(1, Int((sourceRect.width * scale).rounded()))
    config.height = max(1, Int((sourceRect.height * scale).rounded()))
    config.scalesToFit = false
    config.showsCursor = false

    for attempt in 0..<2 {
      guard let filter = await cache.filter(for: displayID, forceRefresh: attempt == 1) else {
        return nil
      }
      do {
        return try await SCScreenshotManager.captureImage(
          contentFilter: filter, configuration: config)
      } catch {
        await cache.invalidate()
      }
    }
    return nil
  }
}
