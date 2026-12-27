import AppKit
import CoreGraphics
import QuartzCore
import ScreenCaptureKit

private final class TopOverlayPanel: NSPanel {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

private final class TransitionStageView: NSView {
  let bgLayer = CALayer()
  let oldLayer = CALayer()
  let newLayer = CALayer()

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.masksToBounds = true
    layer?.backgroundColor = NSColor.clear.cgColor

    bgLayer.contentsGravity = .resize
    bgLayer.zPosition = 0
    oldLayer.contentsGravity = .resize
    oldLayer.zPosition = 1
    newLayer.contentsGravity = .resize
    newLayer.zPosition = 2

    layer?.addSublayer(bgLayer)
    layer?.addSublayer(oldLayer)
    layer?.addSublayer(newLayer)
  }

  required init?(coder: NSCoder) {
    nil
  }
}

private actor FilterCache {
  private var cachedPairs: [CGDirectDisplayID: (full: SCContentFilter, bg: SCContentFilter?)] = [:]

  func baseFilters(
    for displayID: CGDirectDisplayID,
    forceRefresh: Bool = false
  ) async -> (full: SCContentFilter, bg: SCContentFilter?)? {
    if !forceRefresh, let cached = cachedPairs[displayID], cached.bg != nil {
      return cached
    }
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: true)
      guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
        return nil
      }
      let full = SCContentFilter(
        display: display, excludingApplications: [], exceptingWindows: [])
      let menubarWin = content.windows.first(where: {
        $0.windowLayer == 24 && $0.title == "Menubar" && $0.frame.intersects(display.frame)
      })
      let bg = menubarWin.map { SCContentFilter(display: display, excludingWindows: [$0]) }
      let pair = (full: full, bg: bg)
      cachedPairs[displayID] = pair
      return pair
    } catch {
      return nil
    }
  }

  func filterExcludingOverlay(
    for displayID: CGDirectDisplayID,
    overlayWindowID: CGWindowID
  ) async -> SCContentFilter? {
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: true)
      guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
        return nil
      }
      guard let scWin = content.windows.first(where: { $0.windowID == overlayWindowID }) else {
        return nil
      }
      return SCContentFilter(display: display, excludingWindows: [scWin])
    } catch {
      return nil
    }
  }

  func invalidate() {
    cachedPairs.removeAll()
  }
}

@MainActor final class MenuBarSlideTransition {
  private let panel: TopOverlayPanel
  private let stageView = TransitionStageView(frame: NSRect(x: 0, y: 0, width: 240, height: 32))
  private let filterCache = FilterCache()
  private var screenObserver: NSObjectProtocol?
  private var captureTask: Task<Void, Never>?
  private var overlayFilterTask: Task<SCContentFilter?, Never>?
  private var settleWork: DispatchWorkItem?
  private var safetyWork: DispatchWorkItem?
  private var watchdogWork: DispatchWorkItem?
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
      contentRect: NSRect(x: 0, y: 0, width: 240, height: 32),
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
    panel.animationBehavior = .none
    panel.contentView = stageView

    screenObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      MainActor.assumeIsolated {
        self.hideImmediate()
      }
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
    resolveStationaryRightX: (@Sendable () async -> CGFloat?)? = nil,
    animate: Bool,
    shouldCommit: (@MainActor () -> Bool)? = nil,
    onAbort: (@MainActor () -> Void)? = nil,
    performSwap: @escaping @MainActor (@escaping @MainActor () -> Void) -> Bool,
    onDissolveStart: @escaping @MainActor () -> Void
  ) {
    captureTask?.cancel()
    overlayFilterTask?.cancel()
    settleWork?.cancel()
    safetyWork?.cancel()
    watchdogWork?.cancel()
    captureTask = nil
    overlayFilterTask = nil
    settleWork = nil
    safetyWork = nil
    watchdogWork = nil
    generation &+= 1
    let gen = generation

    clearOverlay()

    guard animate, Self.screenCaptureGranted(),
      let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first,
      let displayID =
        (targetScreen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
        .uint32Value
    else {
      if let shouldCommit, !shouldCommit() {
        onAbort?()
        return
      }
      let changed = performSwap({})
      if changed { onDissolveStart() }
      return
    }

    let scale = max(1, targetScreen.backingScaleFactor)
    let barHeight = floor(max(targetScreen.safeAreaInsets.top, NSStatusBar.system.thickness))
    let localMinX = floor(
      (targetScreen.auxiliaryTopRightArea?.minX ?? targetScreen.frame.midX)
        - targetScreen.frame.minX
    )
    let fullMaxX = max(
      localMinX + 120,
      min(targetScreen.frame.width, ceil(targetScreen.frame.width - 170))
    )
    let primaryHeight =
      (NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.screens.first)?
      .frame.height ?? targetScreen.frame.height
    let targetScreenFrame = targetScreen.frame

    // Pre-swap watchdog: if boundary resolution or initial capture stalls, abort overlay and perform instant swap.
    let preWatchdog = DispatchWorkItem { [weak self] in
      guard let self, gen == self.generation else { return }
      self.generation &+= 1
      self.captureTask?.cancel()
      self.captureTask = nil
      self.watchdogWork = nil
      self.clearOverlay()
      if let shouldCommit, !shouldCommit() {
        onAbort?()
        return
      }
      let changed = performSwap({})
      if changed { onDissolveStart() }
    }
    self.watchdogWork = preWatchdog
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: preWatchdog)

    let cache = self.filterCache
    captureTask = Task { @MainActor [weak self] in
      let stationaryRightX = await resolveStationaryRightX?()
      guard let self, gen == self.generation else { return }

      let localMaxX: CGFloat
      if let stationaryRightX {
        let candidate = floor(stationaryRightX - targetScreenFrame.minX) - 1
        localMaxX = candidate >= localMinX + 80 ? min(fullMaxX, candidate) : fullMaxX
      } else {
        localMaxX = fullMaxX
      }
      let stripWidth = localMaxX - localMinX
      let sourceRect = CGRect(x: localMinX, y: 0, width: stripWidth, height: barHeight)
      let globalCaptureRect = CGRect(
        x: targetScreenFrame.minX + localMinX,
        y: primaryHeight - targetScreenFrame.maxY,
        width: stripWidth,
        height: barHeight
      )
      let panelFrame = NSRect(
        x: targetScreenFrame.minX + localMinX,
        y: targetScreenFrame.maxY - barHeight,
        width: stripWidth,
        height: barHeight
      )

      // Step A: capture exact composite old strip, icon-free background strip, and real shadowed framebuffer in parallel.
      let (cgOld, cgBg, cgRealOld) = await Self.captureInitialStrips(
        displayID: displayID,
        sourceRect: sourceRect,
        globalCaptureRect: globalCaptureRect,
        scale: scale,
        cache: cache
      )
      guard gen == self.generation else { return }

      if let shouldCommit, !shouldCommit() {
        self.hideImmediate()
        onAbort?()
        return
      }

      guard let cgOld else {
        self.watchdogWork?.cancel()
        self.watchdogWork = nil
        let changed = performSwap({})
        if changed { onDissolveStart() }
        return
      }

      let oldRendered = Self.renderRGBA(cgOld, preferredSpace: cgOld.colorSpace)
      let oldIcons = cgBg.flatMap { Self.extractTransparentIcons(composite: cgOld, background: $0) }
      let bgForDisplay: CGImage?
      if let cgBg, let cgRealOld {
        bgForDisplay =
          Self.buildShadowedBackground(
            sckBackground: cgBg, sckComposite: cgOld, realComposite: cgRealOld) ?? cgBg
      } else {
        bgForDisplay = cgBg
      }
      let useTransparentMatting = (oldIcons != nil && cgBg != nil)

      // Step B: mount invisible exact cover over the changing region.
      let localBounds = CGRect(origin: .zero, size: panelFrame.size)
      let centerX = localBounds.midX
      let centerY = localBounds.midY
      let center = CGPoint(x: centerX, y: centerY)
      self.panel.setFrame(panelFrame, display: true)
      self.stageView.frame = localBounds
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      for layer in [self.stageView.bgLayer, self.stageView.oldLayer, self.stageView.newLayer] {
        layer.removeAllAnimations()
        layer.bounds = localBounds
        layer.position = center
        layer.contentsScale = scale
      }
      if useTransparentMatting {
        self.stageView.bgLayer.zPosition = 0
        self.stageView.bgLayer.contents = bgForDisplay
        self.stageView.bgLayer.opacity = 1.0

        self.stageView.oldLayer.zPosition = 1
        self.stageView.oldLayer.contents = oldIcons
        self.stageView.oldLayer.opacity = 1.0

        self.stageView.newLayer.zPosition = 2
        self.stageView.newLayer.contents = nil
        self.stageView.newLayer.opacity = 0.0
      } else {
        self.stageView.bgLayer.zPosition = 0
        self.stageView.bgLayer.contents = nil
        self.stageView.bgLayer.opacity = 0.0

        self.stageView.newLayer.zPosition = 1
        self.stageView.newLayer.contents = nil
        self.stageView.newLayer.opacity = 1.0

        self.stageView.oldLayer.zPosition = 2
        self.stageView.oldLayer.contents = cgOld
        self.stageView.oldLayer.opacity = 1.0
      }
      CATransaction.commit()
      self.panel.alphaValue = 1.0
      self.panel.orderFrontRegardless()

      // Post-overlay watchdog: guarantee the overlay is removed even if reveal capture hangs indefinitely.
      self.watchdogWork?.cancel()
      let postWatchdog = DispatchWorkItem { [weak self] in
        guard let self, gen == self.generation else { return }
        self.hideImmediate()
      }
      self.watchdogWork = postWatchdog
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: postWatchdog)

      // Wait one frame so WindowServer composites the overlay before mutating assertion.
      try? await Task.sleep(nanoseconds: 16_000_000)
      guard gen == self.generation else { return }

      // Launch overlay exclusion filter lookup in parallel with swap + settle.
      let overlayWID = CGWindowID(self.panel.windowNumber)
      let filterTask = Task {
        await cache.filterExcludingOverlay(for: displayID, overlayWindowID: overlayWID)
      }
      self.overlayFilterTask = filterTask

      let drift: CGFloat = (direction >= 0) ? 5.0 : -5.0
      var fadeOutStartTime: CFAbsoluteTime = 0
      var revealing = false

      let beginReveal: @MainActor (UInt64) -> Void = { [weak self] delayNs in
        guard let self, gen == self.generation, !revealing else { return }
        revealing = true
        self.safetyWork?.cancel()
        self.safetyWork = nil
        let work = DispatchWorkItem { [weak self] in
          guard let self else { return }
          self.captureTask = Task { @MainActor [weak self] in
            guard let self, gen == self.generation else { return }
            let resolvedFilter: SCContentFilter?
            if let existing = await filterTask.value {
              resolvedFilter = existing
            } else {
              resolvedFilter = await cache.filterExcludingOverlay(
                for: displayID, overlayWindowID: overlayWID)
            }
            guard gen == self.generation else { return }
            let cgNew: CGImage?
            if let resolvedFilter {
              cgNew = await Self.captureSettledNewStrip(
                filter: resolvedFilter,
                sourceRect: sourceRect,
                scale: scale,
                oldBytes: oldRendered?.bytes,
                pixelCount: cgOld.width * cgOld.height,
                preferredSpace: oldRendered?.space
              )
            } else {
              cgNew = nil
            }
            guard gen == self.generation else { return }

            if useTransparentMatting, let bg = cgBg {
              let newIcons = cgNew.flatMap {
                Self.extractTransparentIcons(composite: $0, background: bg)
              }
              guard let newIcons else {
                NSAnimationContext.runAnimationGroup(
                  { ctx in
                    ctx.duration = 0.18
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

              // Ensure old icons have cleanly faded out before new icons emerge.
              let elapsed = CFAbsoluteTimeGetCurrent() - fadeOutStartTime
              if elapsed < 0.17 {
                let remainingNs = UInt64((0.17 - elapsed) * 1_000_000_000.0)
                try? await Task.sleep(nanoseconds: remainingNs)
                guard gen == self.generation else { return }
              }

              // Phase 2: fade new transparent icons in with a subtle micro-glide.
              CATransaction.begin()
              CATransaction.setDisableActions(true)
              self.stageView.newLayer.contents = newIcons
              self.stageView.newLayer.position = CGPoint(x: centerX, y: centerY)
              self.stageView.newLayer.opacity = 1.0
              CATransaction.commit()

              CATransaction.begin()
              CATransaction.setAnimationDuration(0.20)
              CATransaction.setAnimationTimingFunction(
                CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0))
              CATransaction.setCompletionBlock { [weak self] in
                Task { @MainActor in
                  guard let self, gen == self.generation else { return }
                  self.clearOverlay()
                }
              }
              let newPos = CABasicAnimation(keyPath: "position.y")
              newPos.fromValue = centerY - drift
              newPos.toValue = centerY
              let newAlpha = CABasicAnimation(keyPath: "opacity")
              newAlpha.fromValue = 0.0
              newAlpha.toValue = 1.0
              self.stageView.newLayer.add(newPos, forKey: "glideInPos")
              self.stageView.newLayer.add(newAlpha, forKey: "fadeInAlpha")
              CATransaction.commit()
            } else {
              // Opaque / fullscreen menu bar fallback: stationary crossfade.
              onDissolveStart()
              if let cgNew {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.stageView.newLayer.contents = cgNew
                self.stageView.newLayer.position = center
                self.stageView.newLayer.opacity = 1.0
                self.stageView.oldLayer.opacity = 0.0
                CATransaction.commit()

                CATransaction.begin()
                CATransaction.setAnimationDuration(0.24)
                CATransaction.setAnimationTimingFunction(
                  CAMediaTimingFunction(name: .easeInEaseOut))
                CATransaction.setCompletionBlock { [weak self] in
                  Task { @MainActor in
                    guard let self, gen == self.generation else { return }
                    self.clearOverlay()
                  }
                }
                let oldAlpha = CABasicAnimation(keyPath: "opacity")
                oldAlpha.fromValue = 1.0
                oldAlpha.toValue = 0.0
                self.stageView.oldLayer.add(oldAlpha, forKey: "crossfadeOut")
                CATransaction.commit()
              } else {
                NSAnimationContext.runAnimationGroup(
                  { ctx in
                    ctx.duration = 0.20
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
              }
            }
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

      // Step C: trigger real assertion swap behind the overlay.
      let changed = performSwap {
        beginReveal(90_000_000)
      }
      if !changed {
        filterTask.cancel()
        self.hideImmediate()
        onAbort?()
        return
      }

      if useTransparentMatting {
        // Trigger HUD & Phase 1 fade-out immediately to hide swap/settle latency.
        onDissolveStart()
        fadeOutStartTime = CFAbsoluteTimeGetCurrent()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.stageView.oldLayer.position = CGPoint(x: centerX, y: centerY + drift)
        self.stageView.oldLayer.opacity = 0.0
        CATransaction.commit()

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.20)
        CATransaction.setAnimationTimingFunction(
          CAMediaTimingFunction(controlPoints: 0.4, 0.0, 0.2, 1.0))
        let oldPos = CABasicAnimation(keyPath: "position.y")
        oldPos.fromValue = centerY
        oldPos.toValue = centerY + drift
        let oldAlpha = CABasicAnimation(keyPath: "opacity")
        oldAlpha.fromValue = 1.0
        oldAlpha.toValue = 0.0
        self.stageView.oldLayer.add(oldPos, forKey: "glideOutPos")
        self.stageView.oldLayer.add(oldAlpha, forKey: "fadeOutAlpha")
        CATransaction.commit()
      }

      let safety = DispatchWorkItem {
        Task { @MainActor in
          beginReveal(0)
        }
      }
      self.safetyWork = safety
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: safety)
    }
  }

  func hideImmediate() {
    captureTask?.cancel()
    overlayFilterTask?.cancel()
    settleWork?.cancel()
    safetyWork?.cancel()
    watchdogWork?.cancel()
    captureTask = nil
    overlayFilterTask = nil
    settleWork = nil
    safetyWork = nil
    watchdogWork = nil
    generation &+= 1
    clearOverlay()
  }

  private func clearOverlay() {
    watchdogWork?.cancel()
    watchdogWork = nil
    panel.alphaValue = 0
    panel.orderOut(nil)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for layer in [stageView.bgLayer, stageView.oldLayer, stageView.newLayer] {
      layer.removeAllAnimations()
      layer.contents = nil
    }
    CATransaction.commit()
  }

  private nonisolated static func captureInitialStrips(
    displayID: CGDirectDisplayID,
    sourceRect: CGRect,
    globalCaptureRect: CGRect,
    scale: CGFloat,
    cache: FilterCache
  ) async -> (CGImage?, CGImage?, CGImage?) {
    for attempt in 0..<2 {
      guard let pair = await cache.baseFilters(for: displayID, forceRefresh: attempt == 1) else {
        return (nil, nil, nil)
      }
      async let oldTask = captureStrip(filter: pair.full, sourceRect: sourceRect, scale: scale)
      async let bgTask: CGImage? =
        pair.bg != nil
        ? captureStrip(filter: pair.bg!, sourceRect: sourceRect, scale: scale) : nil
      async let realOldTask = captureRealStrip(globalRect: globalCaptureRect)
      let (cgOld, cgBg, cgRealOld) = await (oldTask, bgTask, realOldTask)
      if let cgOld {
        return (cgOld, cgBg, cgRealOld)
      }
      await cache.invalidate()
    }
    return (nil, nil, nil)
  }

  private nonisolated static func captureRealStrip(globalRect: CGRect) async -> CGImage? {
    do {
      return try await SCScreenshotManager.captureImage(in: globalRect)
    } catch {
      return nil
    }
  }

  private nonisolated static func captureStrip(
    filter: SCContentFilter,
    sourceRect: CGRect,
    scale: CGFloat
  ) async -> CGImage? {
    let config = SCStreamConfiguration()
    config.sourceRect = sourceRect
    config.width = max(1, Int((sourceRect.width * scale).rounded()))
    config.height = max(1, Int((sourceRect.height * scale).rounded()))
    config.scalesToFit = false
    config.showsCursor = false
    do {
      return try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: config)
    } catch {
      return nil
    }
  }

  private nonisolated static func captureSettledNewStrip(
    filter: SCContentFilter,
    sourceRect: CGRect,
    scale: CGFloat,
    oldBytes: [UInt8]?,
    pixelCount: Int,
    preferredSpace: CGColorSpace?
  ) async -> CGImage? {
    let maxCaptures = 8
    var prevImg: CGImage?
    var prevBytes: [UInt8]?
    for attempt in 0..<maxCaptures {
      if Task.isCancelled { return nil }
      guard let img = await captureStrip(filter: filter, sourceRect: sourceRect, scale: scale)
      else {
        return prevImg
      }
      let bytes = renderRGBA(img, preferredSpace: preferredSpace)?.bytes
      if let prevBytes, let bytes, img.width * img.height == pixelCount {
        let stable = MenuBarMatting.imagesAreStable(
          first: prevBytes, second: bytes, pixelCount: pixelCount)
        let changedFromOld: Bool
        if let oldBytes {
          changedFromOld = !MenuBarMatting.imagesAreStable(
            first: oldBytes, second: bytes, pixelCount: pixelCount)
        } else {
          changedFromOld = true
        }
        if stable && changedFromOld {
          return img
        }
      }
      prevImg = img
      prevBytes = bytes
      if attempt + 1 < maxCaptures {
        try? await Task.sleep(nanoseconds: 15_000_000)
      }
    }
    return prevImg
  }

  private nonisolated static func renderRGBA(
    _ image: CGImage,
    preferredSpace: CGColorSpace?
  ) -> (bytes: [UInt8], space: CGColorSpace)? {
    let width = image.width
    let height = image.height
    guard width > 0, height > 0 else { return nil }
    let bytesPerRow = width * 4
    let byteCount = bytesPerRow * height
    let bitmapInfo =
      CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    let fallbackSpace =
      CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    var candidates: [CGColorSpace] = []
    if let preferredSpace { candidates.append(preferredSpace) }
    if let cs = image.colorSpace, cs !== preferredSpace { candidates.append(cs) }
    candidates.append(fallbackSpace)

    for space in candidates {
      var bytes = [UInt8](repeating: 0, count: byteCount)
      let ok = bytes.withUnsafeMutableBytes { ptr -> Bool in
        guard
          let ctx = CGContext(
            data: ptr.baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: space,
            bitmapInfo: bitmapInfo
          )
        else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return true
      }
      if ok {
        return (bytes, space)
      }
    }
    return nil
  }

  private nonisolated static func extractTransparentIcons(
    composite: CGImage,
    background: CGImage
  ) -> CGImage? {
    let width = composite.width
    let height = composite.height
    guard width > 0, height > 0, background.width == width, background.height == height else {
      return nil
    }
    let pixelCount = width * height
    let bytesPerRow = width * 4
    let bitmapInfo =
      CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

    guard let compRendered = renderRGBA(composite, preferredSpace: composite.colorSpace),
      let bgRendered = renderRGBA(background, preferredSpace: compRendered.space)
    else {
      return nil
    }
    guard
      MenuBarMatting.backgroundMatchesComposite(
        composite: compRendered.bytes, background: bgRendered.bytes, pixelCount: pixelCount)
    else {
      return nil
    }

    let outBytes = MenuBarMatting.extractPremultipliedForeground(
      composite: compRendered.bytes, background: bgRendered.bytes, pixelCount: pixelCount)
    guard let provider = CGDataProvider(data: Data(outBytes) as CFData) else {
      return nil
    }
    return CGImage(
      width: width,
      height: height,
      bitsPerComponent: 8,
      bitsPerPixel: 32,
      bytesPerRow: bytesPerRow,
      space: compRendered.space,
      bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
      provider: provider,
      decode: nil,
      shouldInterpolate: true,
      intent: .defaultIntent
    )
  }

  private nonisolated static func buildShadowedBackground(
    sckBackground: CGImage,
    sckComposite: CGImage,
    realComposite: CGImage
  ) -> CGImage? {
    let width = sckBackground.width
    let height = sckBackground.height
    guard width > 0, height > 0,
      sckComposite.width == width, sckComposite.height == height,
      realComposite.width == width, realComposite.height == height
    else {
      return nil
    }
    let bytesPerRow = width * 4
    let bitmapInfo =
      CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

    guard
      let realRendered = renderRGBA(
        realComposite, preferredSpace: realComposite.colorSpace ?? sckComposite.colorSpace),
      let sckCompRendered = renderRGBA(sckComposite, preferredSpace: realRendered.space),
      let sckBgRendered = renderRGBA(sckBackground, preferredSpace: realRendered.space)
    else {
      return nil
    }

    let outBytes = MenuBarMatting.applyRealBackgroundShadow(
      sckBackground: sckBgRendered.bytes,
      sckComposite: sckCompRendered.bytes,
      realComposite: realRendered.bytes,
      width: width,
      height: height
    )
    guard let provider = CGDataProvider(data: Data(outBytes) as CFData) else {
      return nil
    }
    return CGImage(
      width: width,
      height: height,
      bitsPerComponent: 8,
      bitsPerPixel: 32,
      bytesPerRow: bytesPerRow,
      space: realRendered.space,
      bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
      provider: provider,
      decode: nil,
      shouldInterpolate: true,
      intent: .defaultIntent
    )
  }
}
