import AppKit
import QuartzCore

extension HUDTintColor {
  func nsColor(fallback: NSColor = .controlAccentColor) -> NSColor {
    guard let rgb else { return fallback }
    return NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
  }
}

private final class HUDPassthroughView: NSView {
  private let disablesVibrancy: Bool

  init(frame frameRect: NSRect = .zero, disablesVibrancy: Bool = true) {
    self.disablesVibrancy = disablesVibrancy
    super.init(frame: frameRect)
    wantsLayer = true
  }

  required init?(coder: NSCoder) {
    nil
  }

  override var allowsVibrancy: Bool { !disablesVibrancy }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }
}

private final class HUDGradientOverlayView: NSView {
  override init(frame frameRect: NSRect = .zero) {
    super.init(frame: frameRect)
    wantsLayer = true
  }

  required init?(coder: NSCoder) {
    nil
  }

  override var allowsVibrancy: Bool { false }

  override func makeBackingLayer() -> CALayer {
    let grad = CAGradientLayer()
    grad.startPoint = CGPoint(x: 0.5, y: 1.0)
    grad.endPoint = CGPoint(x: 0.5, y: 0.0)
    return grad
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  func setColors(_ colors: [CGColor]) {
    guard let grad = layer as? CAGradientLayer else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    grad.locations = nil
    grad.colors = colors
    CATransaction.commit()
  }
}

private final class HUDSpecularRimView: NSView {
  private let rimGradientLayer = CAGradientLayer()
  private let rimMaskLayer = CAShapeLayer()
  private let innerGlowGradientLayer = CAGradientLayer()
  private let innerGlowMaskLayer = CAShapeLayer()

  override init(frame frameRect: NSRect = .zero) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.masksToBounds = true

    rimGradientLayer.startPoint = CGPoint(x: 0.0, y: 1.0)
    rimGradientLayer.endPoint = CGPoint(x: 1.0, y: 0.0)
    rimGradientLayer.colors = [
      NSColor.white.withAlphaComponent(0.86).cgColor,
      NSColor.white.withAlphaComponent(0.22).cgColor,
      NSColor.white.withAlphaComponent(0.18).cgColor,
      NSColor.white.withAlphaComponent(0.68).cgColor,
    ]
    rimGradientLayer.locations = [0.0, 0.32, 0.68, 1.0]

    rimMaskLayer.fillColor = NSColor.clear.cgColor
    rimMaskLayer.strokeColor = NSColor.white.cgColor
    rimMaskLayer.lineWidth = 1.5
    rimGradientLayer.mask = rimMaskLayer

    innerGlowGradientLayer.startPoint = CGPoint(x: 0.0, y: 1.0)
    innerGlowGradientLayer.endPoint = CGPoint(x: 1.0, y: 0.0)
    innerGlowGradientLayer.colors = [
      NSColor.white.withAlphaComponent(0.24).cgColor,
      NSColor.white.withAlphaComponent(0.05).cgColor,
      NSColor.white.withAlphaComponent(0.05).cgColor,
      NSColor.white.withAlphaComponent(0.18).cgColor,
    ]
    innerGlowGradientLayer.locations = [0.0, 0.35, 0.65, 1.0]

    innerGlowMaskLayer.fillColor = NSColor.clear.cgColor
    innerGlowMaskLayer.strokeColor = NSColor.white.cgColor
    innerGlowMaskLayer.lineWidth = 2.6
    innerGlowGradientLayer.mask = innerGlowMaskLayer

    layer?.addSublayer(innerGlowGradientLayer)
    layer?.addSublayer(rimGradientLayer)
  }

  required init?(coder: NSCoder) {
    nil
  }

  override var allowsVibrancy: Bool { false }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override func layout() {
    super.layout()
    let height = max(2, bounds.height)
    let radius = height / 2

    CATransaction.begin()
    CATransaction.setDisableActions(true)

    layer?.cornerRadius = radius

    rimGradientLayer.frame = bounds
    rimMaskLayer.frame = bounds
    let rimRect = bounds.insetBy(dx: 0.75, dy: 0.75)
    let rimCorner = max(1, (rimRect.height) / 2)
    rimMaskLayer.path = CGPath(
      roundedRect: rimRect,
      cornerWidth: rimCorner,
      cornerHeight: rimCorner,
      transform: nil
    )

    innerGlowGradientLayer.frame = bounds
    innerGlowMaskLayer.frame = bounds
    let glowRect = bounds.insetBy(dx: 2.0, dy: 2.0)
    let glowCorner = max(1, (glowRect.height) / 2)
    innerGlowMaskLayer.path = CGPath(
      roundedRect: glowRect,
      cornerWidth: glowCorner,
      cornerHeight: glowCorner,
      transform: nil
    )

    CATransaction.commit()
  }
}

final class HUDCapsuleSurfaceView: NSView {
  static let defaultHeight: CGFloat = 30
  private static let horizontalPadding: CGFloat = 13
  private static let dotHeight: CGFloat = 5
  private static let dotInactiveWidth: CGFloat = 5
  private static let dotActiveWidth: CGFloat = 12
  private static let dotSpacing: CGFloat = 4
  private static let rowSpacing: CGFloat = 7
  private static let numericFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
  private static let titleFont = NSFont.systemFont(ofSize: 11.5, weight: .medium)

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

  private let glassView = NSGlassEffectView()
  private let glassContentContainer = HUDPassthroughView(disablesVibrancy: false)
  private let glassWashView = HUDPassthroughView(disablesVibrancy: true)
  private let glassSheenView = HUDGradientOverlayView()
  private let glassRimView = HUDPassthroughView(disablesVibrancy: true)
  private let glassSpecularRimView = HUDSpecularRimView()

  private let materialView = NSVisualEffectView()
  private let materialTintView = HUDPassthroughView(disablesVibrancy: true)
  private let materialSheenView = HUDGradientOverlayView()
  private let materialBorderView = HUDPassthroughView(disablesVibrancy: true)

  private let contentContainer = HUDPassthroughView(disablesVibrancy: false)
  private let contentRow = NSStackView()
  private let dotsStack = NSStackView()
  private let numericBadge = NSTextField(labelWithString: "")
  private let numericPill = HUDPassthroughView(disablesVibrancy: true)
  private let titleField = NSTextField(labelWithString: "")

  private let gripOverlayView = HUDPassthroughView(disablesVibrancy: true)
  private let gripRingLayer = CAShapeLayer()

  private var contentPinConstraints: [NSLayoutConstraint] = []
  private weak var currentContentHost: NSView?
  private var lastMaskHeight: CGFloat = 0
  private var lastDotKey = ""
  private var startScreenPoint: NSPoint?
  private var cursorPushed = false

  init(frame frameRect: NSRect, withinWindowBlending: Bool) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.backgroundColor = NSColor.clear.cgColor

    // Native macOS 27 Liquid Glass surface (.liquidGlass & .tinted)
    glassView.translatesAutoresizingMaskIntoConstraints = false
    glassView.effectIsInteractive = true
    glassView.isHidden = true

    glassContentContainer.layer?.masksToBounds = true
    glassWashView.translatesAutoresizingMaskIntoConstraints = false
    glassSheenView.translatesAutoresizingMaskIntoConstraints = false
    glassRimView.translatesAutoresizingMaskIntoConstraints = false
    glassRimView.layer?.masksToBounds = true
    glassSpecularRimView.translatesAutoresizingMaskIntoConstraints = false
    glassSpecularRimView.isHidden = true

    glassContentContainer.addSubview(glassWashView)
    glassContentContainer.addSubview(glassSheenView)
    glassContentContainer.addSubview(glassRimView)
    glassContentContainer.addSubview(glassSpecularRimView)
    NSLayoutConstraint.activate(
      Self.pinConstraints(glassWashView, to: glassContentContainer)
        + Self.pinConstraints(glassSheenView, to: glassContentContainer)
        + Self.pinConstraints(glassRimView, to: glassContentContainer)
        + Self.pinConstraints(glassSpecularRimView, to: glassContentContainer)
    )
    glassView.contentView = glassContentContainer

    // AppKit visual effect material surface (.system, .frost, .graphite)
    materialView.translatesAutoresizingMaskIntoConstraints = false
    materialView.blendingMode = withinWindowBlending ? .withinWindow : .behindWindow
    materialView.state = .active
    materialView.material = .hudWindow
    materialView.wantsLayer = true
    materialView.layer?.masksToBounds = true

    materialTintView.translatesAutoresizingMaskIntoConstraints = false
    materialSheenView.translatesAutoresizingMaskIntoConstraints = false
    materialBorderView.translatesAutoresizingMaskIntoConstraints = false
    materialBorderView.layer?.masksToBounds = true

    materialView.addSubview(materialTintView)
    materialView.addSubview(materialSheenView)
    materialView.addSubview(materialBorderView)
    NSLayoutConstraint.activate(
      Self.pinConstraints(materialTintView, to: materialView)
        + Self.pinConstraints(materialSheenView, to: materialView)
        + Self.pinConstraints(materialBorderView, to: materialView)
    )

    // Shared content row (reparented into active host so it always composites cleanly on top)
    dotsStack.orientation = .horizontal
    dotsStack.alignment = .centerY
    dotsStack.spacing = Self.dotSpacing
    dotsStack.translatesAutoresizingMaskIntoConstraints = false

    numericPill.layer?.cornerRadius = 8.5
    numericPill.translatesAutoresizingMaskIntoConstraints = false

    numericBadge.font = Self.numericFont
    numericBadge.alignment = .center
    numericBadge.translatesAutoresizingMaskIntoConstraints = false
    numericPill.addSubview(numericBadge)
    NSLayoutConstraint.activate([
      numericBadge.leadingAnchor.constraint(equalTo: numericPill.leadingAnchor, constant: 6),
      numericBadge.trailingAnchor.constraint(equalTo: numericPill.trailingAnchor, constant: -6),
      numericBadge.centerYAnchor.constraint(equalTo: numericPill.centerYAnchor),
      numericPill.heightAnchor.constraint(equalToConstant: 17),
    ])

    titleField.font = Self.titleFont
    titleField.textColor = .labelColor
    titleField.lineBreakMode = .byTruncatingTail
    titleField.maximumNumberOfLines = 1
    titleField.translatesAutoresizingMaskIntoConstraints = false

    contentRow.orientation = .horizontal
    contentRow.alignment = .centerY
    contentRow.spacing = Self.rowSpacing
    contentRow.translatesAutoresizingMaskIntoConstraints = false
    contentRow.addArrangedSubview(dotsStack)
    contentRow.addArrangedSubview(numericPill)
    contentRow.addArrangedSubview(titleField)

    contentContainer.translatesAutoresizingMaskIntoConstraints = false
    contentContainer.addSubview(contentRow)
    NSLayoutConstraint.activate([
      contentRow.leadingAnchor.constraint(
        equalTo: contentContainer.leadingAnchor, constant: Self.horizontalPadding),
      contentRow.trailingAnchor.constraint(
        equalTo: contentContainer.trailingAnchor, constant: -Self.horizontalPadding),
      contentRow.centerYAnchor.constraint(equalTo: contentContainer.centerYAnchor),
    ])

    // Reposition drag ring overlay
    gripRingLayer.fillColor = NSColor.clear.cgColor
    gripRingLayer.strokeColor = NSColor.controlAccentColor.cgColor
    gripRingLayer.lineWidth = 2.0
    gripRingLayer.lineDashPattern = [4, 3]
    gripRingLayer.isHidden = true
    gripOverlayView.translatesAutoresizingMaskIntoConstraints = false
    gripOverlayView.layer?.addSublayer(gripRingLayer)

    addSubview(materialView)
    addSubview(glassView)
    addSubview(gripOverlayView)
    NSLayoutConstraint.activate(
      Self.pinConstraints(materialView, to: self)
        + Self.pinConstraints(glassView, to: self)
        + Self.pinConstraints(gripOverlayView, to: self)
    )

    mountContent(in: materialView)
    updateGeometry()
  }

  required init?(coder: NSCoder) {
    nil
  }

  private static func pinConstraints(_ child: NSView, to parent: NSView) -> [NSLayoutConstraint] {
    [
      child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
      child.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
      child.topAnchor.constraint(equalTo: parent.topAnchor),
      child.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
    ]
  }

  private static func capsuleMaskImage(height: CGFloat) -> NSImage {
    let safeHeight = max(2, height)
    let radius = safeHeight / 2
    let size = NSSize(width: safeHeight + 2, height: safeHeight)
    let image = NSImage(size: size, flipped: false) { rect in
      NSColor.black.setFill()
      NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
      return true
    }
    image.capInsets = NSEdgeInsets(top: 0, left: radius, bottom: 0, right: radius)
    image.resizingMode = .stretch
    return image
  }

  private static func makeTextShadow(alpha: CGFloat, blurRadius: CGFloat = 2.0) -> NSShadow {
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(alpha)
    shadow.shadowBlurRadius = blurRadius
    shadow.shadowOffset = NSSize(width: 0, height: -0.5)
    return shadow
  }

  static func measureWidth(
    pageName: String,
    pageIndex: Int,
    pageCount: Int,
    style: HUDIndicatorStyle
  ) -> CGFloat {
    let safeCount = max(1, pageCount)
    let safeIndex = min(max(0, pageIndex), safeCount - 1)
    let horizontalPad = horizontalPadding * 2
    let dotsWidth =
      CGFloat(max(0, safeCount - 1)) * dotInactiveWidth + dotActiveWidth
      + CGFloat(max(0, safeCount - 1)) * dotSpacing
    let textWidth = ceil(
      (pageName as NSString).size(withAttributes: [.font: titleFont]).width
    )
    let badgeText = "\(safeIndex + 1)/\(safeCount)"
    let badgeWidth =
      ceil((badgeText as NSString).size(withAttributes: [.font: numericFont]).width) + 12
    switch style {
    case .dotsAndTitle:
      return min(max(horizontalPad + dotsWidth + rowSpacing + textWidth + 2, 98), 224)
    case .numericAndTitle:
      return min(max(horizontalPad + badgeWidth + rowSpacing + textWidth + 2, 98), 224)
    case .dotsOnly:
      return min(max(horizontalPad + dotsWidth + 2, 54), 184)
    }
  }

  private func mountContent(in host: NSView) {
    guard currentContentHost !== host else { return }
    NSLayoutConstraint.deactivate(contentPinConstraints)
    contentContainer.removeFromSuperview()
    host.addSubview(contentContainer, positioned: .above, relativeTo: nil)
    contentPinConstraints = Self.pinConstraints(contentContainer, to: host)
    NSLayoutConstraint.activate(contentPinConstraints)
    currentContentHost = host
  }

  func setGripRingVisible(_ visible: Bool) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    gripRingLayer.isHidden = !visible
    CATransaction.commit()
  }

  override func layout() {
    super.layout()
    updateGeometry()
  }

  private func updateGeometry() {
    let height = max(2, bounds.height)
    let radius = height / 2

    CATransaction.begin()
    CATransaction.setDisableActions(true)

    glassView.cornerRadius = radius
    glassContentContainer.layer?.cornerRadius = radius
    glassWashView.layer?.cornerRadius = radius
    glassSheenView.layer?.cornerRadius = radius
    glassRimView.layer?.cornerRadius = radius

    materialView.layer?.cornerRadius = radius
    materialTintView.layer?.cornerRadius = radius
    materialSheenView.layer?.cornerRadius = radius
    materialBorderView.layer?.cornerRadius = radius

    if abs(height - lastMaskHeight) > 0.25 {
      lastMaskHeight = height
      materialView.maskImage = Self.capsuleMaskImage(height: height)
    }

    gripRingLayer.frame = bounds
    gripRingLayer.path = CGPath(
      roundedRect: bounds.insetBy(dx: 1, dy: 1),
      cornerWidth: max(1, radius - 1),
      cornerHeight: max(1, radius - 1),
      transform: nil
    )

    CATransaction.commit()
  }

  func applyStyle(
    appearance: AppearanceConfig,
    pageIndex: Int,
    pageCount: Int,
    pageName: String,
    forceRebuildDots: Bool
  ) {
    let safeCount = max(1, pageCount)
    let safeIndex = min(max(0, pageIndex), safeCount - 1)
    let dotKey = "\(safeIndex)/\(safeCount)"
    let tint = HUDStyleMath.clampedTint(appearance.hudTintIntensity)
    let resolvedTint = appearance.hudTintColor.nsColor()

    titleField.stringValue = pageName
    numericBadge.stringValue = "\(safeIndex + 1)/\(safeCount)"

    let useGlassHost: Bool
    let textColor: NSColor
    let textShadow: NSShadow?
    let activeDotColor: NSColor
    let inactiveDotColor: NSColor
    let pillBg: NSColor
    let pillFg: NSColor
    let isDarkKey: Bool

    CATransaction.begin()
    CATransaction.setDisableActions(true)

    switch appearance.hudTheme {
    case .system:
      useGlassHost = true
      isDarkKey = tint > 0.60
      glassView.appearance = nil
      glassView.style = .regular
      glassView.tintColor =
        tint > 0.02 ? resolvedTint.withAlphaComponent(tint * 0.25) : nil
      glassWashView.layer?.backgroundColor = NSColor.clear.cgColor
      glassSheenView.setColors([NSColor.clear.cgColor, NSColor.clear.cgColor])
      glassRimView.layer?.borderWidth = 0
      glassSpecularRimView.isHidden = true

      if isDarkKey {
        textColor = .white
        textShadow = Self.makeTextShadow(alpha: 0.24)
        activeDotColor = .white
        inactiveDotColor = NSColor.white.withAlphaComponent(0.45)
        pillBg = NSColor.white.withAlphaComponent(0.18)
      } else {
        textColor = .labelColor
        textShadow = nil
        activeDotColor = resolvedTint
        inactiveDotColor = NSColor.secondaryLabelColor.withAlphaComponent(0.45)
        pillBg = NSColor.labelColor.withAlphaComponent(0.14)
      }
      pillFg = textColor

    case .liquidGlass:
      useGlassHost = true
      isDarkKey = true
      glassView.appearance = NSAppearance(named: .darkAqua)
      glassView.style = .clear
      glassView.tintColor =
        tint > 0.05 ? resolvedTint.withAlphaComponent(tint * 0.26) : nil
      glassWashView.layer?.backgroundColor =
        NSColor(srgbRed: 0.10, green: 0.11, blue: 0.16, alpha: 0.16).cgColor
      glassSheenView.setColors([
        NSColor.white.withAlphaComponent(0.18).cgColor,
        NSColor.white.withAlphaComponent(0.02).cgColor,
        NSColor.white.withAlphaComponent(0.09).cgColor,
      ])
      glassRimView.layer?.borderWidth = 0
      glassSpecularRimView.isHidden = false

      textColor = .white
      textShadow = Self.makeTextShadow(alpha: 0.42, blurRadius: 2.5)
      activeDotColor = resolvedTint
      inactiveDotColor = NSColor.white.withAlphaComponent(0.50)
      pillBg = NSColor.white.withAlphaComponent(0.20)
      pillFg = .white

    case .frost:
      useGlassHost = false
      isDarkKey = false
      materialView.appearance = NSAppearance(named: .aqua)
      materialView.material = .popover
      let frostBase = NSColor(srgbRed: 0.96, green: 0.985, blue: 1.0, alpha: 0.30)
      let frostTarget = resolvedTint.withAlphaComponent(0.45)
      let frostFill =
        frostBase.blended(withFraction: tint * 0.30, of: frostTarget) ?? frostBase
      materialTintView.layer?.backgroundColor = frostFill.cgColor
      materialSheenView.setColors([
        NSColor.white.withAlphaComponent(0.38).cgColor,
        NSColor.white.withAlphaComponent(0.05).cgColor,
      ])
      materialBorderView.layer?.borderColor =
        NSColor.white.withAlphaComponent(0.82).cgColor
      materialBorderView.layer?.borderWidth = 1.15

      textColor = NSColor(srgbRed: 0.08, green: 0.10, blue: 0.15, alpha: 0.92)
      textShadow = nil
      activeDotColor = resolvedTint
      inactiveDotColor = NSColor(white: 0.15, alpha: 0.28)
      pillBg = NSColor(white: 0.0, alpha: 0.09)
      pillFg = textColor

    case .graphite:
      useGlassHost = false
      isDarkKey = true
      materialView.appearance = NSAppearance(named: .darkAqua)
      materialView.material = .hudWindow
      let graphiteBase = NSColor(
        srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 0.36 + tint * 0.26)
      let graphiteFill: NSColor
      if appearance.hudTintColor != .accent {
        graphiteFill =
          graphiteBase.blended(
            withFraction: tint * 0.18, of: resolvedTint.withAlphaComponent(0.55))
          ?? graphiteBase
      } else {
        graphiteFill = graphiteBase
      }
      materialTintView.layer?.backgroundColor = graphiteFill.cgColor
      materialSheenView.setColors([
        NSColor.white.withAlphaComponent(0.18).cgColor,
        NSColor.clear.cgColor,
      ])
      materialBorderView.layer?.borderColor =
        NSColor.white.withAlphaComponent(0.28).cgColor
      materialBorderView.layer?.borderWidth = 0.95

      textColor = .white
      textShadow = Self.makeTextShadow(alpha: 0.25)
      activeDotColor = appearance.hudTintColor == .accent ? .white : resolvedTint
      inactiveDotColor = NSColor.white.withAlphaComponent(0.38)
      pillBg = NSColor.white.withAlphaComponent(0.16)
      pillFg = .white

    case .tinted:
      useGlassHost = true
      isDarkKey = true
      glassView.appearance = NSAppearance(named: .aqua)
      glassView.style = .clear
      glassView.tintColor = resolvedTint.withAlphaComponent(0.65 + tint * 0.35)
      glassWashView.layer?.backgroundColor =
        resolvedTint.withAlphaComponent(0.58 + tint * 0.38).cgColor
      glassSheenView.setColors([
        NSColor.white.withAlphaComponent(0.28).cgColor,
        NSColor.clear.cgColor,
      ])
      glassRimView.layer?.borderWidth = 0
      glassSpecularRimView.isHidden = true

      textColor = .white
      textShadow = Self.makeTextShadow(alpha: 0.28)
      activeDotColor = .white
      inactiveDotColor = NSColor.white.withAlphaComponent(0.52)
      pillBg = NSColor.white.withAlphaComponent(0.24)
      pillFg = .white
    }

    glassView.isHidden = !useGlassHost
    materialView.isHidden = useGlassHost
    gripRingLayer.strokeColor = activeDotColor.cgColor
    numericPill.layer?.backgroundColor = pillBg.cgColor
    CATransaction.commit()

    mountContent(in: useGlassHost ? glassContentContainer : materialView)

    titleField.textColor = textColor
    titleField.shadow = textShadow
    numericBadge.textColor = pillFg
    numericBadge.shadow = textShadow

    let showDots = appearance.hudIndicatorStyle != .numericAndTitle
    let showNumeric = appearance.hudIndicatorStyle == .numericAndTitle
    let showTitle = appearance.hudIndicatorStyle != .dotsOnly

    dotsStack.isHidden = !showDots
    numericPill.isHidden = !showNumeric
    titleField.isHidden = !showTitle

    let styleKey =
      "\(dotKey)|\(appearance.hudTheme.rawValue)|\(appearance.hudTintColor.rawValue)|\(String(format: "%.2f", tint))|\(isDarkKey)"
    if forceRebuildDots || styleKey != lastDotKey {
      lastDotKey = styleKey
      for view in dotsStack.arrangedSubviews {
        dotsStack.removeArrangedSubview(view)
        view.removeFromSuperview()
      }
      for i in 0..<safeCount {
        let dot = HUDPassthroughView(disablesVibrancy: true)
        let isActive = (i == safeIndex)
        dot.layer?.cornerRadius = Self.dotHeight / 2
        dot.layer?.backgroundColor =
          isActive ? activeDotColor.cgColor : inactiveDotColor.cgColor
        if appearance.hudTheme == .liquidGlass {
          dot.layer?.shadowColor = NSColor.black.cgColor
          dot.layer?.shadowOpacity = 0.28
          dot.layer?.shadowRadius = 2.0
          dot.layer?.shadowOffset = CGSize(width: 0, height: -0.5)
        }
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
          dot.widthAnchor.constraint(
            equalToConstant: isActive ? Self.dotActiveWidth : Self.dotInactiveWidth),
          dot.heightAnchor.constraint(equalToConstant: Self.dotHeight),
        ])
        dotsStack.addArrangedSubview(dot)
      }
    }
  }

  func cancelDragIfNeeded() {
    if cursorPushed {
      NSCursor.pop()
      cursorPushed = false
    }
    startScreenPoint = nil
  }

  override func viewWillMove(toWindow newWindow: NSWindow?) {
    if newWindow == nil {
      cancelDragIfNeeded()
    }
    super.viewWillMove(toWindow: newWindow)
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
  private let surface: HUDCapsuleSurfaceView
  private let dockGlow = DockGlowOverlay()
  private var dismissWork: DispatchWorkItem?
  private var showGeneration: UInt64 = 0
  private let hudHeight: CGFloat = HUDCapsuleSurfaceView.defaultHeight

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

    surface = HUDCapsuleSurfaceView(
      frame: NSRect(x: 0, y: 0, width: 120, height: hudHeight),
      withinWindowBlending: false
    )
    panel.contentView = surface

    surface.onDragBegin = { [weak self] in
      self?.handleDragBegin()
    }
    surface.onDragDelta = { [weak self] delta in
      self?.handleDragDelta(delta)
    }
    surface.onDragEnd = { [weak self] in
      self?.handleDragEnd()
    }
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

  private func syncPanelShadow(for theme: HUDTheme) {
    let shouldHaveShadow = (theme != .liquidGlass)
    if panel.hasShadow != shouldHaveShadow {
      panel.hasShadow = shouldHaveShadow
    }
    panel.invalidateShadow()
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
    surface.isDragEnabled = true
    panel.ignoresMouseEvents = false
    surface.setGripRingVisible(true)
    panel.invalidateCursorRects(for: surface)

    let safeCount = max(1, pageCount)
    let safeIndex = min(max(0, pageIndex), safeCount - 1)
    lastPageIndex = safeIndex
    lastPageCount = safeCount
    lastPageName = pageName
    surface.applyStyle(
      appearance: appearance,
      pageIndex: safeIndex,
      pageCount: safeCount,
      pageName: pageName,
      forceRebuildDots: false
    )

    let hudWidth = HUDCapsuleSurfaceView.measureWidth(
      pageName: pageName,
      pageIndex: safeIndex,
      pageCount: safeCount,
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
    panel.setFrame(frame, display: true)
    surface.layoutSubtreeIfNeeded()
    panel.alphaValue = 1
    syncPanelShadow(for: appearance.hudTheme)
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
    surface.applyStyle(
      appearance: appearance,
      pageIndex: lastPageIndex,
      pageCount: lastPageCount,
      pageName: lastPageName,
      forceRebuildDots: true
    )
    let width = HUDCapsuleSurfaceView.measureWidth(
      pageName: lastPageName,
      pageIndex: lastPageIndex,
      pageCount: lastPageCount,
      style: appearance.hudIndicatorStyle
    )
    let newSize = CGSize(width: width, height: hudHeight)
    let frame = NSRect(origin: panel.frame.origin, size: newSize)
    panel.setFrame(frame, display: true)
    surface.layoutSubtreeIfNeeded()
    syncPanelShadow(for: appearance.hudTheme)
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

  func previewAppearanceChange(
    pageIndex: Int,
    pageCount: Int,
    pageName: String,
    appearance: AppearanceConfig,
    screen: NSScreen?,
    placements: [String: DisplayHUDPlacement]
  ) {
    if isRepositioning {
      updateRepositionAppearance(appearance)
      return
    }
    show(
      pageIndex: pageIndex,
      pageCount: pageCount,
      pageName: pageName,
      animate: false,
      appearance: appearance,
      screen: screen,
      placements: placements,
      duration: 2.0
    )
  }

  func exitRepositionMode() {
    guard isRepositioning else { return }
    isRepositioning = false
    onSavePlacement = nil
    surface.cancelDragIfNeeded()
    surface.isDragEnabled = false
    panel.ignoresMouseEvents = true
    surface.setGripRingVisible(false)
    panel.invalidateCursorRects(for: surface)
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
    let wasVisible = panel.isVisible && panel.alphaValue > 0.05

    surface.applyStyle(
      appearance: appearance,
      pageIndex: safeIndex,
      pageCount: safeCount,
      pageName: pageName,
      forceRebuildDots: false
    )

    let hudWidth = HUDCapsuleSurfaceView.measureWidth(
      pageName: pageName,
      pageIndex: safeIndex,
      pageCount: safeCount,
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

    if !wasVisible {
      let startOrigin = NSPoint(x: targetOrigin.x + offset.x, y: targetOrigin.y + offset.y)
      panel.setFrame(NSRect(origin: startOrigin, size: targetFrame.size), display: true)
      surface.layoutSubtreeIfNeeded()
      panel.alphaValue = animate ? 0 : 1
      syncPanelShadow(for: appearance.hudTheme)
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
      surface.layoutSubtreeIfNeeded()
      syncPanelShadow(for: appearance.hudTheme)
    } else {
      panel.setFrame(targetFrame, display: true)
      surface.layoutSubtreeIfNeeded()
      panel.alphaValue = 1
      syncPanelShadow(for: appearance.hudTheme)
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
    surface.cancelDragIfNeeded()
    surface.isDragEnabled = false
    panel.ignoresMouseEvents = true
    surface.setGripRingVisible(false)
    dockGlow.hideImmediate()
    panel.alphaValue = 0
    panel.orderOut(nil)
    if wasRepositioning {
      onExitRepositionMode?()
    }
  }
}
