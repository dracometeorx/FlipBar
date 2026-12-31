import AppKit
import CoreGraphics
import QuartzCore

enum DisplayIdentity {
  static func key(for screen: NSScreen) -> String {
    if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
      let displayID = CGDirectDisplayID(number.uint32Value)
      if let unmanagedUUID = CGDisplayCreateUUIDFromDisplayID(displayID) {
        let uuid = unmanagedUUID.takeRetainedValue()
        if let cfStr = CFUUIDCreateString(nil, uuid) {
          return cfStr as String
        }
      }
    }
    return "\(screen.localizedName)-\(Int(screen.frame.width))x\(Int(screen.frame.height))"
  }

  static func summaryName(for screen: NSScreen) -> String {
    let name = screen.localizedName.trimmingCharacters(in: .whitespacesAndNewlines)
    return name.isEmpty ? "\(Int(screen.frame.width))×\(Int(screen.frame.height))" : name
  }
}

@MainActor final class DockGlowOverlay {
  private let panel: NSPanel
  private let canvasView = NSView()
  private let glowLayer = CAGradientLayer()
  private let fadeMask = CAGradientLayer()
  private var pulseGeneration: UInt64 = 0

  init() {
    panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 200, height: 18),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    panel.alphaValue = 0

    canvasView.wantsLayer = true
    canvasView.layer?.backgroundColor = NSColor.clear.cgColor
    canvasView.layer?.addSublayer(glowLayer)
    glowLayer.mask = fadeMask
    panel.contentView = canvasView
  }

  private func configure(edge: HUDDockEdge, around hudFrame: NSRect, on screen: NSScreen, color: NSColor) {
    let sf = screen.frame
    let thickness: CGFloat = 14
    let spanPad: CGFloat = 46
    let glowFrame: NSRect

    switch edge {
    case .top:
      let barH = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
      let width = min(sf.width, hudFrame.width + spanPad * 2)
      let x = min(max(hudFrame.midX - width / 2, sf.minX), sf.maxX - width)
      let y = sf.maxY - barH - thickness
      glowFrame = NSRect(x: x.rounded(), y: y.rounded(), width: width.rounded(), height: thickness)
      glowLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
      glowLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
      fadeMask.startPoint = CGPoint(x: 0.0, y: 0.5)
      fadeMask.endPoint = CGPoint(x: 1.0, y: 0.5)
    case .bottom:
      let width = min(sf.width, hudFrame.width + spanPad * 2)
      let x = min(max(hudFrame.midX - width / 2, sf.minX), sf.maxX - width)
      glowFrame = NSRect(x: x.rounded(), y: sf.minY.rounded(), width: width.rounded(), height: thickness)
      glowLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
      glowLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
      fadeMask.startPoint = CGPoint(x: 0.0, y: 0.5)
      fadeMask.endPoint = CGPoint(x: 1.0, y: 0.5)
    case .left:
      let height = min(sf.height, hudFrame.height + spanPad * 2)
      let y = min(max(hudFrame.midY - height / 2, sf.minY), sf.maxY - height)
      glowFrame = NSRect(x: sf.minX.rounded(), y: y.rounded(), width: thickness, height: height.rounded())
      glowLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
      glowLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
      fadeMask.startPoint = CGPoint(x: 0.5, y: 0.0)
      fadeMask.endPoint = CGPoint(x: 0.5, y: 1.0)
    case .right:
      let height = min(sf.height, hudFrame.height + spanPad * 2)
      let y = min(max(hudFrame.midY - height / 2, sf.minY), sf.maxY - height)
      glowFrame = NSRect(
        x: (sf.maxX - thickness).rounded(), y: y.rounded(), width: thickness, height: height.rounded())
      glowLayer.startPoint = CGPoint(x: 1.0, y: 0.5)
      glowLayer.endPoint = CGPoint(x: 0.0, y: 0.5)
      fadeMask.startPoint = CGPoint(x: 0.5, y: 0.0)
      fadeMask.endPoint = CGPoint(x: 0.5, y: 1.0)
    case .none:
      return
    }

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    panel.setFrame(glowFrame, display: true)
    let localBounds = CGRect(origin: .zero, size: glowFrame.size)
    canvasView.frame = localBounds
    glowLayer.frame = localBounds
    fadeMask.frame = localBounds
    glowLayer.colors = [
      color.withAlphaComponent(0.75).cgColor,
      color.withAlphaComponent(0.28).cgColor,
      color.withAlphaComponent(0.0).cgColor,
    ]
    glowLayer.locations = [0.0, 0.35, 1.0]
    fadeMask.colors = [
      NSColor.clear.cgColor,
      NSColor.white.cgColor,
      NSColor.white.cgColor,
      NSColor.clear.cgColor,
    ]
    fadeMask.locations = [0.0, 0.25, 0.75, 1.0]
    CATransaction.commit()
  }

  func show(
    edge: HUDDockEdge,
    around hudFrame: NSRect,
    on screen: NSScreen,
    color: NSColor,
    animated: Bool
  ) {
    guard edge != .none else {
      hide(animated: animated)
      return
    }
    pulseGeneration &+= 1
    configure(edge: edge, around: hudFrame, on: screen, color: color)
    panel.orderFrontRegardless()
    if animated {
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = 0.14
        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
        panel.animator().alphaValue = 1.0
      }
    } else {
      panel.alphaValue = 1.0
    }
  }

  func pulse(
    edge: HUDDockEdge,
    around hudFrame: NSRect,
    on screen: NSScreen,
    color: NSColor
  ) {
    guard edge != .none else { return }
    pulseGeneration &+= 1
    let gen = pulseGeneration
    configure(edge: edge, around: hudFrame, on: screen, color: color)
    panel.alphaValue = 0
    panel.orderFrontRegardless()
    NSAnimationContext.runAnimationGroup(
      { ctx in
        ctx.duration = 0.18
        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
        panel.animator().alphaValue = 0.92
      },
      completionHandler: { [weak self] in
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
          Task { @MainActor in
            guard let self, gen == self.pulseGeneration else { return }
            self.hide(animated: true)
          }
        }
      }
    )
  }

  func hide(animated: Bool) {
    pulseGeneration &+= 1
    let gen = pulseGeneration
    guard panel.isVisible else { return }
    if animated {
      NSAnimationContext.runAnimationGroup(
        { ctx in
          ctx.duration = 0.25
          ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
          panel.animator().alphaValue = 0
        },
        completionHandler: { [weak self] in
          Task { @MainActor in
            guard let self, gen == self.pulseGeneration else { return }
            self.panel.orderOut(nil)
          }
        }
      )
    } else {
      panel.alphaValue = 0
      panel.orderOut(nil)
    }
  }

  func hideImmediate() {
    pulseGeneration &+= 1
    panel.alphaValue = 0
    panel.orderOut(nil)
  }
}
