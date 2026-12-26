import AppKit
import CoreGraphics
import QuartzCore
import ScreenCaptureKit

private final class TopOverlayPanel: NSPanel {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

private final class RollStageView: NSView {
  let oldLayer = CALayer()
  let newLayer = CALayer()

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.masksToBounds = true
    oldLayer.contentsGravity = .resize
    newLayer.contentsGravity = .resize
    layer?.addSublayer(oldLayer)
    layer?.addSublayer(newLayer)
  }

  required init?(coder: NSCoder) {
    nil
  }
}

private actor FilterCache {
  private var filters: [CGDirectDisplayID: SCContentFilter] = [:]

  func filter(
    for displayID: CGDirectDisplayID,
    excludingWindowID: CGWindowID?,
    forceRefresh: Bool = false
  ) async -> SCContentFilter? {
    if excludingWindowID == nil, !forceRefresh, let cached = filters[displayID] {
      return cached
    }
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: true)
      guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
        return nil
      }
      if let excludingWindowID {
        let scWin = content.windows.first(where: { $0.windowID == excludingWindowID })
        return SCContentFilter(display: display, excludingWindows: scWin.map { [$0] } ?? [])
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
  private let backdrop = NSVisualEffectView()
  private let stageView = RollStageView(frame: NSRect(x: 0, y: 0, width: 240, height: 33))
  private let filterCache = FilterCache()
  private var screenObserver: NSObjectProtocol?
  private var captureTask: Task<Void, Never>?
  private var settleWork: DispatchWorkItem?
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

    backdrop.material = .menu
    backdrop.blendingMode = .behindWindow
    backdrop.state = .active
    backdrop.wantsLayer = true
    backdrop.layer?.masksToBounds = true
    backdrop.addSubview(stageView)
    panel.contentView = backdrop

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
    direction: Int,
    stationaryRightX: CGFloat?,
    animate: Bool,
    performSwap: @escaping @MainActor (@escaping @MainActor () -> Void) -> Bool,
    onDissolveStart: @escaping @MainActor () -> Void
  ) {
    captureTask?.cancel()
    settleWork?.cancel()
    safetyWork?.cancel()
    captureTask = nil
    settleWork = nil
    safetyWork = nil
    generation &+= 1
    let gen = generation

    clearOverlay()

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
    let fullMaxX = max(
      localMinX + 120,
      min(targetScreen.frame.width, ceil(targetScreen.frame.width - 170))
    )
    let localMaxX: CGFloat
    if let stationaryRightX {
      let candidate = floor(stationaryRightX - targetScreen.frame.minX) - 6
      localMaxX = candidate >= localMinX + 80 ? min(fullMaxX, candidate) : fullMaxX
    } else {
      localMaxX = fullMaxX
    }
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
      // Step A: capture exact 1:1 old page strip.
      let cgOld = await Self.captureStrip(
        displayID: displayID,
        sourceRect: sourceRect,
        scale: scale,
        excludingWindowID: nil,
        cache: cache
      )
      guard let self, gen == self.generation else { return }

      guard let cgOld else {
        let changed = performSwap({})
        if changed { onDissolveStart() }
        return
      }

      // Step B: mount old snapshot opaquely over the changing region.
      let localBounds = CGRect(origin: .zero, size: panelFrame.size)
      self.panel.setFrame(panelFrame, display: true)
      self.backdrop.frame = localBounds
      self.stageView.frame = localBounds
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      self.stageView.oldLayer.removeAllAnimations()
      self.stageView.newLayer.removeAllAnimations()
      self.stageView.oldLayer.bounds = localBounds
      self.stageView.oldLayer.position = CGPoint(x: localBounds.midX, y: localBounds.midY)
      self.stageView.oldLayer.contentsScale = scale
      self.stageView.oldLayer.contents = cgOld
      self.stageView.oldLayer.opacity = 1.0
      self.stageView.newLayer.contents = nil
      self.stageView.newLayer.opacity = 0.0
      CATransaction.commit()
      self.panel.alphaValue = 1.0
      self.panel.orderFrontRegardless()

      // Wait one display frame so WindowServer composites old snapshot before mutating assertion.
      try? await Task.sleep(nanoseconds: 16_000_000)
      guard gen == self.generation else { return }

      var rolling = false
      let beginRoll: @MainActor (UInt64) -> Void = { [weak self] delayNs in
        guard let self, gen == self.generation, !rolling else { return }
        rolling = true
        self.safetyWork?.cancel()
        self.safetyWork = nil
        let work = DispatchWorkItem { [weak self] in
          guard let self else { return }
          self.captureTask = Task { @MainActor [weak self] in
            guard let self, gen == self.generation else { return }
            let overlayWID = CGWindowID(self.panel.windowNumber)
            let cgNew = await Self.captureStrip(
              displayID: displayID,
              sourceRect: sourceRect,
              scale: scale,
              excludingWindowID: overlayWID,
              cache: cache
            )
            guard gen == self.generation else { return }

            onDissolveStart()

            guard let cgNew else {
              // Fallback: gentle alpha dissolve if post-swap capture fails.
              NSAnimationContext.runAnimationGroup(
                { ctx in
                  ctx.duration = 0.24
                  ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                  self.panel.animator().alphaValue = 0
                },
                completionHandler: { [weak self] in
                  Task { @MainActor in
                    guard let self, gen == self.generation else { return }
                    self.clearOverlay()
                  }
                }
              )
              return
            }

            // Main path: 120Hz directional Vertical Roll + Fade!
            let h = localBounds.height
            let centerX = localBounds.midX
            let centerY = localBounds.midY
            let dy: CGFloat = (direction >= 0) ? h : -h
            let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            let duration: CFTimeInterval = 0.30

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.stageView.oldLayer.bounds = localBounds
            self.stageView.oldLayer.position = CGPoint(x: centerX, y: centerY + dy)
            self.stageView.oldLayer.opacity = 0.0

            self.stageView.newLayer.bounds = localBounds
            self.stageView.newLayer.position = CGPoint(x: centerX, y: centerY)
            self.stageView.newLayer.contentsScale = scale
            self.stageView.newLayer.contents = cgNew
            self.stageView.newLayer.opacity = 1.0
            CATransaction.commit()

            CATransaction.begin()
            CATransaction.setAnimationDuration(duration)
            CATransaction.setAnimationTimingFunction(timing)
            CATransaction.setCompletionBlock { [weak self] in
              Task { @MainActor in
                guard let self, gen == self.generation else { return }
                self.clearOverlay()
              }
            }

            let oldPos = CABasicAnimation(keyPath: "position.y")
            oldPos.fromValue = centerY
            oldPos.toValue = centerY + dy
            let oldAlpha = CABasicAnimation(keyPath: "opacity")
            oldAlpha.fromValue = 1.0
            oldAlpha.toValue = 0.0

            let newPos = CABasicAnimation(keyPath: "position.y")
            newPos.fromValue = centerY - dy
            newPos.toValue = centerY
            let newAlpha = CABasicAnimation(keyPath: "opacity")
            newAlpha.fromValue = 0.0
            newAlpha.toValue = 1.0

            self.stageView.oldLayer.add(oldPos, forKey: "rollOutPos")
            self.stageView.oldLayer.add(oldAlpha, forKey: "rollOutAlpha")
            self.stageView.newLayer.add(newPos, forKey: "rollInPos")
            self.stageView.newLayer.add(newAlpha, forKey: "rollInAlpha")
            CATransaction.commit()
          }
        }
        self.settleWork = work
        if delayNs == 0 {
          DispatchQueue.main.async(execute: work)
        } else {
          let delaySec = Double(delayNs) / 1_000_000_000.0
          DispatchQueue.main.asyncAfter(deadline: .now() + delaySec, execute: work)
        }
      }

      // Step C: trigger real assertion swap behind our opaque overlay.
      let changed = performSwap {
        beginRoll(80_000_000)
      }
      if !changed {
        self.hideImmediate()
        return
      }

      let safety = DispatchWorkItem {
        Task { @MainActor in
          beginRoll(0)
        }
      }
      self.safetyWork = safety
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: safety)
    }
  }

  func hideImmediate() {
    captureTask?.cancel()
    settleWork?.cancel()
    safetyWork?.cancel()
    captureTask = nil
    settleWork = nil
    safetyWork = nil
    generation &+= 1
    clearOverlay()
  }

  private func clearOverlay() {
    panel.alphaValue = 0
    panel.orderOut(nil)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    stageView.oldLayer.removeAllAnimations()
    stageView.newLayer.removeAllAnimations()
    stageView.oldLayer.contents = nil
    stageView.newLayer.contents = nil
    CATransaction.commit()
  }

  private nonisolated static func captureStrip(
    displayID: CGDirectDisplayID,
    sourceRect: CGRect,
    scale: CGFloat,
    excludingWindowID: CGWindowID?,
    cache: FilterCache
  ) async -> CGImage? {
    let config = SCStreamConfiguration()
    config.sourceRect = sourceRect
    config.width = max(1, Int((sourceRect.width * scale).rounded()))
    config.height = max(1, Int((sourceRect.height * scale).rounded()))
    config.scalesToFit = false
    config.showsCursor = false

    let attempts = excludingWindowID == nil ? 2 : 1
    for attempt in 0..<attempts {
      guard
        let filter = await cache.filter(
          for: displayID,
          excludingWindowID: excludingWindowID,
          forceRefresh: attempt == 1
        )
      else {
        return nil
      }
      do {
        return try await SCScreenshotManager.captureImage(
          contentFilter: filter, configuration: config)
      } catch {
        if excludingWindowID == nil {
          await cache.invalidate()
        }
      }
    }
    return nil
  }
}
