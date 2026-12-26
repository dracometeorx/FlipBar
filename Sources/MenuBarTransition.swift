import AppKit
import QuartzCore

private final class TopOverlayPanel: NSPanel {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

@MainActor final class MenuBarTransition {
  private let panel: TopOverlayPanel
  private let veil: NSVisualEffectView
  private let maskLayer = CAGradientLayer()
  private var swapWork: DispatchWorkItem?
  private var fadeOutWork: DispatchWorkItem?
  private var generation: UInt64 = 0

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

    veil = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 240, height: 32))
    veil.material = .menu
    veil.blendingMode = .behindWindow
    veil.state = .active
    veil.wantsLayer = true

    maskLayer.startPoint = CGPoint(x: 0, y: 0.5)
    maskLayer.endPoint = CGPoint(x: 1, y: 0.5)
    maskLayer.locations = [0.0, 0.08, 0.90, 1.0]
    maskLayer.colors = [
      NSColor.clear.cgColor,
      NSColor.black.cgColor,
      NSColor.black.cgColor,
      NSColor.clear.cgColor,
    ]
    veil.layer?.mask = maskLayer
    panel.contentView = veil
  }

  func run(
    screen: NSScreen?,
    changingMaxX: CGFloat?,
    animate: Bool,
    performSwap: @escaping @MainActor () -> Void
  ) {
    swapWork?.cancel()
    fadeOutWork?.cancel()
    generation &+= 1
    let gen = generation

    guard animate, let s = screen ?? NSScreen.main ?? NSScreen.screens.first else {
      hideImmediate()
      performSwap()
      return
    }

    let barHeight = max(s.safeAreaInsets.top, NSStatusBar.system.thickness)
    let minX = (s.auxiliaryTopRightArea?.minX ?? s.frame.midX) + 2
    let fallbackMaxX = s.frame.maxX - 180
    let rawMaxX = changingMaxX.map { $0 + 18 } ?? fallbackMaxX
    let maxX = min(max(rawMaxX, minX + 140), s.frame.maxX - 155)
    let rect = NSRect(
      x: floor(minX),
      y: floor(s.frame.maxY - barHeight),
      width: ceil(max(140, maxX - minX)),
      height: ceil(barHeight)
    )

    panel.setFrame(rect, display: true)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    maskLayer.frame = CGRect(origin: .zero, size: rect.size)
    CATransaction.commit()

    if !panel.isVisible {
      panel.orderFrontRegardless()
    }

    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.055
      ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
      panel.animator().alphaValue = 0.90
    }

    let swap = DispatchWorkItem { [weak self] in
      Task { @MainActor in
        guard let self, gen == self.generation else { return }
        performSwap()
      }
    }
    swapWork = swap
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.045, execute: swap)

    let fadeOut = DispatchWorkItem { [weak self] in
      Task { @MainActor in
        guard let self, gen == self.generation else { return }
        NSAnimationContext.runAnimationGroup(
          { ctx in
            ctx.duration = 0.15
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.panel.animator().alphaValue = 0
          },
          completionHandler: { [weak self] in
            Task { @MainActor in
              guard let self, gen == self.generation else { return }
              self.panel.orderOut(nil)
            }
          }
        )
      }
    }
    fadeOutWork = fadeOut
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.125, execute: fadeOut)
  }

  func hideImmediate() {
    swapWork?.cancel()
    fadeOutWork?.cancel()
    swapWork = nil
    fadeOutWork = nil
    generation &+= 1
    panel.alphaValue = 0
    panel.orderOut(nil)
  }
}
