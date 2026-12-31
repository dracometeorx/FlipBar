import AppKit
import QuartzCore

extension HUDTintColor {
  func nsColor(fallback: NSColor = .controlAccentColor) -> NSColor {
    guard let rgb else { return fallback }
    return NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
  }
}

private final class HUDDraggableEffectView: NSVisualEffectView {
  var isDragEnabled = false {
    didSet {
      if !isDragEnabled {
        cancelDragIfNeeded()
      }
    }
  }
  var onDragBegin: (() -> Void)?
  var onDragDelta: ((NSPoint) -> Void)?
  var onDragEnd: (() -> Void)?

  private var startScreenPoint: NSPoint?
  private var cursorPushed = false

  func cancelDragIfNeeded() {
    if cursorPushed {
      NSCursor.pop()
      cursorPushed = false
    }
    startScreenPoint = nil
  }

  override func resetCursorRects() {
    super.resetCursorRects()
    if isDragEnabled {
      addCursorRect(bounds, cursor: .openHand)
    }
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    isDragEnabled
  }

  override func mouseDown(with event: NSEvent) {
    guard isDragEnabled else {
      super.mouseDown(with: event)
      return
    }
    startScreenPoint = NSEvent.mouseLocation
    if !cursorPushed {
      NSCursor.closedHand.push()
      cursorPushed = true
    }
    onDragBegin?()
  }

  override func mouseDragged(with event: NSEvent) {
    guard isDragEnabled, let start = startScreenPoint else {
      super.mouseDragged(with: event)
      return
    }
    let current = NSEvent.mouseLocation
    onDragDelta?(NSPoint(x: current.x - start.x, y: current.y - start.y))
  }

  override func mouseUp(with event: NSEvent) {
    guard isDragEnabled else {
      cancelDragIfNeeded()
      super.mouseUp(with: event)
      return
    }
    let hadDrag = startScreenPoint != nil
    cancelDragIfNeeded()
    if hadDrag {
      onDragEnd?()
    }
  }
}

@MainActor final class PageFlipHUD {
  private let panel: NSPanel
  private let backdrop: HUDDraggableEffectView
  private let tintLayer = CALayer()
  private let highlightLayer = CAGradientLayer()
  private let gripRingLayer = CAShapeLayer()
  private let contentRow = NSStackView()
  private let dotsStack = NSStackView()
  private let numericBadge = NSTextField(labelWithString: "")
  private let numericPill = NSView()
  private let titleField = NSTextField(labelWithString: "")
  private let dockGlow = DockGlowOverlay()
  private var dismissWork: DispatchWorkItem?
  private var lastDotKey = ""
  private var showGeneration: UInt64 = 0
  private let hudHeight: CGFloat = 26

  private var isRepositioning = false
  private var dragInitialOrigin: NSPoint = .zero
  private var activeAppearance = AppearanceConfig()
  private var lastSnapResult: HUDSnapResult?
  private var lastSnapScreen: NSScreen?
  private var lastSnapScreenIndex: Int?
  private var lastAlignedX = false
  private var lastAlignedY = false
  private var lastDockedEdge: HUDDockEdge = .none
  private var lastPageIndex = 0
  private var lastPageCount = 2
  private var lastPageName = ""
  private var onSavePlacement: ((String, DisplayHUDPlacement) -> Void)?
  var onExitRepositionMode: (() -> Void)?

  init() {
    panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 120, height: hudHeight),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.ignoresMouseEvents = true
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    panel.alphaValue = 0

    backdrop = HUDDraggableEffectView(frame: NSRect(x: 0, y: 0, width: 120, height: hudHeight))
    backdrop.material = .hudWindow
    backdrop.blendingMode = .behindWindow
    backdrop.state = .active
    backdrop.maskImage = Self.capsuleMaskImage(height: hudHeight)
    backdrop.wantsLayer = true
    backdrop.layer?.cornerRadius = hudHeight / 2
    backdrop.layer?.masksToBounds = true
    backdrop.layer?.borderWidth = 0.75
    backdrop.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor

    tintLayer.cornerRadius = hudHeight / 2
    tintLayer.masksToBounds = true
    tintLayer.zPosition = -2
    backdrop.layer?.addSublayer(tintLayer)

    highlightLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
    highlightLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
    highlightLayer.cornerRadius = hudHeight / 2
    highlightLayer.masksToBounds = true
    highlightLayer.zPosition = -1
    backdrop.layer?.addSublayer(highlightLayer)

    gripRingLayer.fillColor = NSColor.clear.cgColor
    gripRingLayer.strokeColor = NSColor.controlAccentColor.cgColor
    gripRingLayer.lineWidth = 2.0
    gripRingLayer.lineDashPattern = [4, 3]
    gripRingLayer.isHidden = true
    gripRingLayer.zPosition = 5
    backdrop.layer?.addSublayer(gripRingLayer)

    dotsStack.orientation = .horizontal
    dotsStack.alignment = .centerY
    dotsStack.spacing = 4
    dotsStack.translatesAutoresizingMaskIntoConstraints = false

    numericPill.wantsLayer = true
    numericPill.layer?.cornerRadius = 8
    numericPill.translatesAutoresizingMaskIntoConstraints = false

    numericBadge.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
    numericBadge.alignment = .center
    numericBadge.translatesAutoresizingMaskIntoConstraints = false
    numericPill.addSubview(numericBadge)
    NSLayoutConstraint.activate([
      numericBadge.leadingAnchor.constraint(equalTo: numericPill.leadingAnchor, constant: 6),
      numericBadge.trailingAnchor.constraint(equalTo: numericPill.trailingAnchor, constant: -6),
      numericBadge.centerYAnchor.constraint(equalTo: numericPill.centerYAnchor),
      numericPill.heightAnchor.constraint(equalToConstant: 16),
    ])

    titleField.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
    titleField.textColor = .labelColor
    titleField.lineBreakMode = .byTruncatingTail
    titleField.maximumNumberOfLines = 1
    titleField.translatesAutoresizingMaskIntoConstraints = false

    contentRow.orientation = .horizontal
    contentRow.alignment = .centerY
    contentRow.spacing = 7
    contentRow.translatesAutoresizingMaskIntoConstraints = false
    contentRow.addArrangedSubview(dotsStack)
    contentRow.addArrangedSubview(numericPill)
    contentRow.addArrangedSubview(titleField)

    backdrop.addSubview(contentRow)
    panel.contentView = backdrop

    NSLayoutConstraint.activate([
      contentRow.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor, constant: 12),
      contentRow.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor, constant: -12),
      contentRow.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
    ])

    backdrop.onDragBegin = { [weak self] in
      self?.handleDragBegin()
    }
    backdrop.onDragDelta = { [weak self] delta in
      self?.handleDragDelta(delta)
    }
    backdrop.onDragEnd = { [weak self] in
      self?.handleDragEnd()
    }
  }

  private static func capsuleMaskImage(height: CGFloat) -> NSImage {
    let radius = height / 2
    let size = NSSize(width: height + 2, height: height)
    let image = NSImage(size: size, flipped: false) { rect in
      NSColor.black.setFill()
      NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
      return true
    }
    image.capInsets = NSEdgeInsets(top: 0, left: radius, bottom: 0, right: radius)
    image.resizingMode = .stretch
    return image
  }

  private func layoutEffectLayers(size: NSSize) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let bounds = CGRect(origin: .zero, size: size)
    tintLayer.frame = bounds
    highlightLayer.frame = bounds
    gripRingLayer.frame = bounds
    gripRingLayer.path = CGPath(
      roundedRect: bounds.insetBy(dx: 1, dy: 1),
      cornerWidth: (size.height - 2) / 2,
      cornerHeight: (size.height - 2) / 2,
      transform: nil
    )
    CATransaction.commit()
  }

  private func handleDragBegin() {
    dragInitialOrigin = panel.frame.origin
    lastAlignedX = false
    lastAlignedY = false
    lastDockedEdge = .none
    lastSnapResult = nil
    lastSnapScreen = nil
    lastSnapScreenIndex = nil
  }

  private func handleDragDelta(_ delta: NSPoint) {
    let size = panel.frame.size
    let rawOrigin = NSPoint(x: dragInitialOrigin.x + delta.x, y: dragInitialOrigin.y + delta.y)
    let rawFrame = NSRect(origin: rawOrigin, size: size)
    let screens = NSScreen.screens
    guard
      let idx = HUDPlacementMath.selectTargetScreenIndex(
        pointer: NSEvent.mouseLocation,
        hudFrame: rawFrame,
        screenFrames: screens.map(\.frame),
        lastIndex: lastSnapScreenIndex
      )
    else { return }
    let targetScreen = screens[idx]
    lastSnapScreenIndex = idx

    let barH = max(targetScreen.safeAreaInsets.top, NSStatusBar.system.thickness)
    let snap = HUDPlacementMath.evaluateDrag(
      rawOrigin: rawOrigin,
      screenFrame: targetScreen.frame,
      menuBarHeight: barH,
      hudSize: size
    )

    if (snap.alignedCenterX && !lastAlignedX) || (snap.alignedCenterY && !lastAlignedY) {
      Haptics.alignCenter(enabled: activeAppearance.hapticFeedback)
    }
    if snap.dockedEdge != .none && snap.dockedEdge != lastDockedEdge {
      Haptics.dockSnap(enabled: activeAppearance.hapticFeedback)
    }
    lastAlignedX = snap.alignedCenterX
    lastAlignedY = snap.alignedCenterY
    lastDockedEdge = snap.dockedEdge
    lastSnapResult = snap
    lastSnapScreen = targetScreen

    let nextFrame = NSRect(origin: snap.origin, size: size)
    panel.setFrame(nextFrame, display: true)
    panel.invalidateShadow()

    if snap.dockedEdge != .none && activeAppearance.dockGlowEnabled {
      dockGlow.show(
        edge: snap.dockedEdge,
        around: nextFrame,
        on: targetScreen,
        color: activeAppearance.dockGlowColor.nsColor(),
        animated: true
      )
    } else {
      dockGlow.hide(animated: true)
    }
  }

  private func handleDragEnd() {
    guard let snap = lastSnapResult, let screen = lastSnapScreen else { return }
    let key = DisplayIdentity.key(for: screen)
    onSavePlacement?(key, snap.placement)
    if snap.dockedEdge != .none && activeAppearance.dockGlowEnabled {
      dockGlow.pulse(
        edge: snap.dockedEdge,
        around: panel.frame,
        on: screen,
        color: activeAppearance.dockGlowColor.nsColor()
      )
    } else {
      dockGlow.hide(animated: true)
    }
  }

  private func applyStyle(
    from appearance: AppearanceConfig,
    safeIndex: Int,
    safeCount: Int,
    dotKey: String,
    forceRebuildDots: Bool
  ) {
    let tint = HUDStyleMath.clampedTint(appearance.hudTintIntensity)
    let resolvedTint = appearance.hudTintColor.nsColor()

    let isDarkTheme: Bool
    let borderColor: NSColor
    let borderWidth: CGFloat
    let tintFill: NSColor
    let highlightColors: [CGColor]
    let textColor: NSColor
    let activeDotColor: NSColor
    let inactiveDotColor: NSColor
    let pillBg: NSColor
    let pillFg: NSColor

    switch appearance.hudTheme {
    case .system:
      backdrop.appearance = nil
      backdrop.material = .hudWindow
      isDarkTheme = false
      tintFill = resolvedTint.withAlphaComponent(tint * 0.35)
      highlightColors = [NSColor.clear.cgColor, NSColor.clear.cgColor]
      borderColor = NSColor.labelColor.withAlphaComponent(0.14)
      borderWidth = 0.75
      textColor = .labelColor
      activeDotColor = resolvedTint
      inactiveDotColor = NSColor.secondaryLabelColor.withAlphaComponent(0.42)
      pillBg = NSColor.labelColor.withAlphaComponent(0.10)
      pillFg = .labelColor

    case .liquidGlass:
      backdrop.appearance = nil
      backdrop.material = .fullScreenUI
      isDarkTheme = false
      tintFill = resolvedTint.withAlphaComponent(tint * 0.45)
      highlightColors = [
        NSColor.white.withAlphaComponent(0.34).cgColor,
        NSColor.white.withAlphaComponent(0.03).cgColor,
      ]
      borderColor = NSColor.white.withAlphaComponent(0.32)
      borderWidth = 1.0
      textColor = tint > 0.55 ? .white : .labelColor
      activeDotColor = tint > 0.55 ? .white : resolvedTint
      inactiveDotColor = (tint > 0.55 ? NSColor.white : NSColor.secondaryLabelColor)
        .withAlphaComponent(0.44)
      pillBg = (tint > 0.55 ? NSColor.white : NSColor.labelColor).withAlphaComponent(0.16)
      pillFg = textColor

    case .frost:
      backdrop.appearance = nil
      backdrop.material = .popover
      isDarkTheme = false
      tintFill =
        NSColor.white.withAlphaComponent(0.22).blended(
          withFraction: tint * 0.45, of: resolvedTint)
        ?? resolvedTint.withAlphaComponent(tint * 0.22)
      highlightColors = [
        NSColor.white.withAlphaComponent(0.24).cgColor,
        NSColor.white.withAlphaComponent(0.06).cgColor,
      ]
      borderColor = NSColor.white.withAlphaComponent(0.28)
      borderWidth = 0.85
      textColor = .labelColor
      activeDotColor = resolvedTint
      inactiveDotColor = NSColor.secondaryLabelColor.withAlphaComponent(0.38)
      pillBg = NSColor.labelColor.withAlphaComponent(0.09)
      pillFg = .labelColor

    case .graphite:
      backdrop.appearance = NSAppearance(named: .darkAqua)
      backdrop.material = .hudWindow
      isDarkTheme = true
      tintFill = NSColor(white: 0.10, alpha: 0.55 + tint * 0.30)
      highlightColors = [
        NSColor.white.withAlphaComponent(0.12).cgColor,
        NSColor.clear.cgColor,
      ]
      borderColor = NSColor.white.withAlphaComponent(0.18)
      borderWidth = 0.85
      textColor = .white
      activeDotColor = appearance.hudTintColor == .accent ? NSColor.white : resolvedTint
      inactiveDotColor = NSColor.white.withAlphaComponent(0.36)
      pillBg = NSColor.white.withAlphaComponent(0.16)
      pillFg = .white

    case .tinted:
      backdrop.appearance = NSAppearance(named: .darkAqua)
      backdrop.material = .hudWindow
      isDarkTheme = true
      tintFill = resolvedTint.withAlphaComponent(0.45 + tint * 0.45)
      highlightColors = [
        NSColor.white.withAlphaComponent(0.22).cgColor,
        NSColor.black.withAlphaComponent(0.08).cgColor,
      ]
      borderColor = NSColor.white.withAlphaComponent(0.28)
      borderWidth = 0.9
      textColor = .white
      activeDotColor = .white
      inactiveDotColor = NSColor.white.withAlphaComponent(0.42)
      pillBg = NSColor.white.withAlphaComponent(0.22)
      pillFg = .white
    }

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    tintLayer.backgroundColor = tintFill.cgColor
    highlightLayer.colors = highlightColors
    backdrop.layer?.borderColor = borderColor.cgColor
    backdrop.layer?.borderWidth = borderWidth
    gripRingLayer.strokeColor = activeDotColor.cgColor
    CATransaction.commit()

    titleField.textColor = textColor
    numericBadge.textColor = pillFg
    numericBadge.stringValue = "\(safeIndex + 1)/\(safeCount)"
    numericPill.layer?.backgroundColor = pillBg.cgColor

    let showDots = appearance.hudIndicatorStyle != .numericAndTitle
    let showNumeric = appearance.hudIndicatorStyle == .numericAndTitle
    let showTitle = appearance.hudIndicatorStyle != .dotsOnly

    dotsStack.isHidden = !showDots
    numericPill.isHidden = !showNumeric
    titleField.isHidden = !showTitle

    let styleKey =
      "\(dotKey)|\(appearance.hudTheme.rawValue)|\(appearance.hudTintColor.rawValue)|\(String(format: "%.2f", tint))|\(isDarkTheme)"
    if forceRebuildDots || styleKey != lastDotKey {
      lastDotKey = styleKey
      for view in dotsStack.arrangedSubviews {
        dotsStack.removeArrangedSubview(view)
        view.removeFromSuperview()
      }
      for i in 0..<safeCount {
        let dot = NSView()
        dot.wantsLayer = true
        let isActive = (i == safeIndex)
        dot.layer?.cornerRadius = 2.5
        dot.layer?.backgroundColor = isActive ? activeDotColor.cgColor : inactiveDotColor.cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
          dot.widthAnchor.constraint(equalToConstant: isActive ? 12 : 5),
          dot.heightAnchor.constraint(equalToConstant: 5),
        ])
        dotsStack.addArrangedSubview(dot)
      }
    }
  }

  private func measureWidth(
    pageName: String,
    safeIndex: Int,
    safeCount: Int,
    style: HUDIndicatorStyle
  ) -> CGFloat {
    let horizontalPad: CGFloat = 24
    let dotsWidth = CGFloat(max(0, safeCount - 1)) * 5 + 12 + CGFloat(max(0, safeCount - 1)) * 4
    let textWidth = ceil(
      (pageName as NSString).size(withAttributes: [.font: titleField.font!]).width
    )
    let badgeText = "\(safeIndex + 1)/\(safeCount)"
    let badgeWidth =
      ceil((badgeText as NSString).size(withAttributes: [.font: numericBadge.font!]).width) + 12
    switch style {
    case .dotsAndTitle:
      return min(max(horizontalPad + dotsWidth + 7 + textWidth + 2, 96), 220)
    case .numericAndTitle:
      return min(max(horizontalPad + badgeWidth + 7 + textWidth + 2, 96), 220)
    case .dotsOnly:
      return min(max(horizontalPad + dotsWidth + 2, 52), 180)
    }
  }

  func enterRepositionMode(
    pageIndex: Int,
    pageCount: Int,
    pageName: String,
    appearance: AppearanceConfig,
    screen: NSScreen?,
    placements: [String: DisplayHUDPlacement],
    onSavePlacement: @escaping (String, DisplayHUDPlacement) -> Void
  ) {
    dismissWork?.cancel()
    dismissWork = nil
    showGeneration &+= 1
    isRepositioning = true
    activeAppearance = appearance
    self.onSavePlacement = onSavePlacement
    backdrop.isDragEnabled = true
    panel.ignoresMouseEvents = false
    gripRingLayer.isHidden = false
    panel.windowController?.window?.invalidateCursorRects(for: backdrop)
    backdrop.window?.invalidateCursorRects(for: backdrop)

    let safeCount = max(1, pageCount)
    let safeIndex = min(max(0, pageIndex), safeCount - 1)
    lastPageIndex = safeIndex
    lastPageCount = safeCount
    lastPageName = pageName
    titleField.stringValue = pageName
    applyStyle(
      from: appearance,
      safeIndex: safeIndex,
      safeCount: safeCount,
      dotKey: "\(safeIndex)/\(safeCount)",
      forceRebuildDots: false
    )

    let hudWidth = measureWidth(
      pageName: pageName,
      safeIndex: safeIndex,
      safeCount: safeCount,
      style: appearance.hudIndicatorStyle
    )
    let hudSize = CGSize(width: hudWidth, height: hudHeight)
    let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
    var targetOrigin = CGPoint.zero
    var placement: DisplayHUDPlacement?
    if let s = targetScreen {
      let key = DisplayIdentity.key(for: s)
      placement = placements[key]
      let barH = max(s.safeAreaInsets.top, NSStatusBar.system.thickness)
      targetOrigin = HUDPlacementMath.resolvedOrigin(
        placement: placement,
        screenFrame: s.frame,
        menuBarHeight: barH,
        auxTopRightMidX: s.auxiliaryTopRightArea?.midX,
        hudSize: hudSize
      )
    }
    let frame = NSRect(origin: targetOrigin, size: hudSize)
    layoutEffectLayers(size: hudSize)
    panel.setFrame(frame, display: true)
    panel.alphaValue = 1
    panel.invalidateShadow()
    panel.orderFrontRegardless()

    if let s = targetScreen, let edge = placement?.dockEdge, edge != .none,
      appearance.dockGlowEnabled
    {
      dockGlow.show(
        edge: edge, around: frame, on: s, color: appearance.dockGlowColor.nsColor(), animated: true)
    } else {
      dockGlow.hide(animated: true)
    }
  }

  func updateRepositionAppearance(_ appearance: AppearanceConfig) {
    activeAppearance = appearance
    guard isRepositioning else { return }
    applyStyle(
      from: appearance,
      safeIndex: lastPageIndex,
      safeCount: lastPageCount,
      dotKey: "\(lastPageIndex)/\(lastPageCount)",
      forceRebuildDots: true
    )
    let width = measureWidth(
      pageName: lastPageName,
      safeIndex: lastPageIndex,
      safeCount: lastPageCount,
      style: appearance.hudIndicatorStyle
    )
    let newSize = CGSize(width: width, height: hudHeight)
    let frame = NSRect(origin: panel.frame.origin, size: newSize)
    layoutEffectLayers(size: newSize)
    panel.setFrame(frame, display: true)
    if let screen = lastSnapScreen ?? panel.screen ?? NSScreen.main,
      lastDockedEdge != .none,
      appearance.dockGlowEnabled
    {
      dockGlow.show(
        edge: lastDockedEdge,
        around: frame,
        on: screen,
        color: appearance.dockGlowColor.nsColor(),
        animated: true
      )
    } else if !appearance.dockGlowEnabled {
      dockGlow.hide(animated: true)
    }
  }

  func exitRepositionMode() {
    guard isRepositioning else { return }
    isRepositioning = false
    onSavePlacement = nil
    backdrop.cancelDragIfNeeded()
    backdrop.isDragEnabled = false
    panel.ignoresMouseEvents = true
    gripRingLayer.isHidden = true
    backdrop.window?.invalidateCursorRects(for: backdrop)
    dockGlow.hide(animated: true)
    hideImmediate()
    onExitRepositionMode?()
  }

  func show(
    pageIndex: Int,
    pageCount: Int,
    pageName: String,
    animate: Bool,
    appearance: AppearanceConfig,
    screen: NSScreen?,
    placements: [String: DisplayHUDPlacement] = [:],
    duration: TimeInterval = 0.90
  ) {
    if isRepositioning {
      exitRepositionMode()
    }
    dismissWork?.cancel()
    showGeneration &+= 1
    let gen = showGeneration
    activeAppearance = appearance

    let safeCount = max(1, pageCount)
    let safeIndex = min(max(0, pageIndex), safeCount - 1)
    let dotKey = "\(safeIndex)/\(safeCount)"
    let wasVisible = panel.isVisible && panel.alphaValue > 0.05

    titleField.stringValue = pageName
    applyStyle(
      from: appearance,
      safeIndex: safeIndex,
      safeCount: safeCount,
      dotKey: dotKey,
      forceRebuildDots: false
    )

    let hudWidth = measureWidth(
      pageName: pageName,
      safeIndex: safeIndex,
      safeCount: safeCount,
      style: appearance.hudIndicatorStyle
    )
    let hudSize = CGSize(width: hudWidth, height: hudHeight)

    let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
    var targetOrigin = CGPoint.zero
    var placement: DisplayHUDPlacement?
    if let s = targetScreen {
      let key = DisplayIdentity.key(for: s)
      placement = placements[key]
      let barHeight = max(s.safeAreaInsets.top, NSStatusBar.system.thickness)
      targetOrigin = HUDPlacementMath.resolvedOrigin(
        placement: placement,
        screenFrame: s.frame,
        menuBarHeight: barHeight,
        auxTopRightMidX: s.auxiliaryTopRightArea?.midX,
        hudSize: hudSize
      )
    }
    let dockEdge = placement?.dockEdge ?? .none
    let offset = HUDPlacementMath.slideOffset(for: dockEdge, distance: animate ? 6 : 0)
    let targetFrame = NSRect(origin: targetOrigin, size: hudSize)
    layoutEffectLayers(size: targetFrame.size)

    if !wasVisible {
      let startOrigin = NSPoint(x: targetOrigin.x + offset.x, y: targetOrigin.y + offset.y)
      panel.setFrame(NSRect(origin: startOrigin, size: targetFrame.size), display: true)
      panel.alphaValue = animate ? 0 : 1
      panel.invalidateShadow()
      panel.orderFrontRegardless()
      if animate {
        NSAnimationContext.runAnimationGroup { ctx in
          ctx.duration = 0.18
          ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
          panel.animator().setFrame(targetFrame, display: true)
          panel.animator().alphaValue = 1
        }
      }
    } else if animate {
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = 0.14
        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
        panel.animator().setFrame(targetFrame, display: true)
        panel.animator().alphaValue = 1
      }
      panel.invalidateShadow()
    } else {
      panel.setFrame(targetFrame, display: true)
      panel.alphaValue = 1
      panel.invalidateShadow()
    }

    if let s = targetScreen, dockEdge != .none, appearance.dockGlowEnabled, animate {
      dockGlow.pulse(
        edge: dockEdge, around: targetFrame, on: s, color: appearance.dockGlowColor.nsColor())
    }

    let work = DispatchWorkItem { [weak self] in
      Task { @MainActor in
        guard let self, gen == self.showGeneration else { return }
        if animate {
          let exitOffset = HUDPlacementMath.slideOffset(for: dockEdge, distance: 4)
          var exitFrame = self.panel.frame
          exitFrame.origin.x = targetOrigin.x + exitOffset.x
          exitFrame.origin.y = targetOrigin.y + exitOffset.y
          NSAnimationContext.runAnimationGroup(
            { ctx in
              ctx.duration = 0.20
              ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
              self.panel.animator().setFrame(exitFrame, display: true)
              self.panel.animator().alphaValue = 0
            },
            completionHandler: { [weak self] in
              Task { @MainActor in
                guard let self, gen == self.showGeneration else { return }
                self.panel.orderOut(nil)
              }
            }
          )
        } else {
          self.panel.alphaValue = 0
          self.panel.orderOut(nil)
        }
      }
    }
    dismissWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
  }

  func hideImmediate() {
    let wasRepositioning = isRepositioning
    dismissWork?.cancel()
    dismissWork = nil
    showGeneration &+= 1
    isRepositioning = false
    onSavePlacement = nil
    backdrop.cancelDragIfNeeded()
    backdrop.isDragEnabled = false
    panel.ignoresMouseEvents = true
    gripRingLayer.isHidden = true
    dockGlow.hideImmediate()
    panel.alphaValue = 0
    panel.orderOut(nil)
    if wasRepositioning {
      onExitRepositionMode?()
    }
  }
}
