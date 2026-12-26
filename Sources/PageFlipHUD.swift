import AppKit
import QuartzCore

@MainActor final class PageFlipHUD {
  private let panel: NSPanel
  private let backdrop: NSVisualEffectView
  private let contentRow = NSStackView()
  private let dotsStack = NSStackView()
  private let titleField = NSTextField(labelWithString: "")
  private var dismissWork: DispatchWorkItem?
  private var lastDotKey = ""
  private var showGeneration: UInt64 = 0

  init() {
    let hudHeight: CGFloat = 26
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

    backdrop = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 120, height: hudHeight))
    backdrop.material = .hudWindow
    backdrop.blendingMode = .behindWindow
    backdrop.state = .active
    backdrop.maskImage = Self.capsuleMaskImage(height: hudHeight)
    backdrop.wantsLayer = true
    backdrop.layer?.cornerRadius = hudHeight / 2
    backdrop.layer?.masksToBounds = true
    backdrop.layer?.borderWidth = 0.75
    backdrop.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor

    dotsStack.orientation = .horizontal
    dotsStack.alignment = .centerY
    dotsStack.spacing = 4
    dotsStack.translatesAutoresizingMaskIntoConstraints = false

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
    contentRow.addArrangedSubview(titleField)

    backdrop.addSubview(contentRow)
    panel.contentView = backdrop

    NSLayoutConstraint.activate([
      contentRow.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor, constant: 12),
      contentRow.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor, constant: -12),
      contentRow.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
    ])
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

  func show(
    pageIndex: Int,
    pageCount: Int,
    pageName: String,
    animate: Bool,
    screen: NSScreen?
  ) {
    dismissWork?.cancel()
    showGeneration &+= 1
    let gen = showGeneration

    let safeCount = max(1, pageCount)
    let safeIndex = min(max(0, pageIndex), safeCount - 1)
    let dotKey = "\(safeIndex)/\(safeCount)"
    let wasVisible = panel.isVisible && panel.alphaValue > 0.05

    titleField.stringValue = pageName

    if dotKey != lastDotKey {
      lastDotKey = dotKey
      for view in dotsStack.arrangedSubviews {
        dotsStack.removeArrangedSubview(view)
        view.removeFromSuperview()
      }
      for i in 0..<safeCount {
        let dot = NSView()
        dot.wantsLayer = true
        let isActive = (i == safeIndex)
        dot.layer?.cornerRadius = 2.5
        dot.layer?.backgroundColor = isActive
          ? NSColor.controlAccentColor.cgColor
          : NSColor.secondaryLabelColor.withAlphaComponent(0.42).cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
          dot.widthAnchor.constraint(equalToConstant: isActive ? 12 : 5),
          dot.heightAnchor.constraint(equalToConstant: 5),
        ])
        dotsStack.addArrangedSubview(dot)
      }
    }

    let textWidth = ceil(
      (pageName as NSString).size(withAttributes: [.font: titleField.font!]).width
    )
    let dotsWidth = CGFloat(max(0, safeCount - 1)) * 5 + 12 + CGFloat(max(0, safeCount - 1)) * 4
    let rawWidth = 12 + dotsWidth + 7 + textWidth + 12 + 2
    let hudWidth = min(max(rawWidth, 96), 210)
    let hudHeight: CGFloat = 26

    let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
    var targetOrigin = NSPoint(x: 0, y: 0)
    if let s = targetScreen {
      let barHeight = max(s.safeAreaInsets.top, NSStatusBar.system.thickness)
      let y = s.frame.maxY - barHeight - hudHeight - 6
      let centerX = s.auxiliaryTopRightArea?.midX ?? (s.frame.maxX - 240)
      let clampedX = min(max(centerX - hudWidth / 2, s.frame.minX + 12), s.frame.maxX - hudWidth - 12)
      targetOrigin = NSPoint(x: round(clampedX), y: round(y))
    }
    let targetFrame = NSRect(origin: targetOrigin, size: NSSize(width: hudWidth, height: hudHeight))
    backdrop.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor

    if !wasVisible {
      let startOrigin = NSPoint(x: targetOrigin.x, y: targetOrigin.y + (animate ? 6 : 0))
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

    let work = DispatchWorkItem { [weak self] in
      Task { @MainActor in
        guard let self, gen == self.showGeneration else { return }
        if animate {
          var exitFrame = self.panel.frame
          exitFrame.origin.y = targetOrigin.y + 4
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
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.90, execute: work)
  }

  func hideImmediate() {
    dismissWork?.cancel()
    dismissWork = nil
    showGeneration &+= 1
    panel.alphaValue = 0
    panel.orderOut(nil)
  }
}
