import AppKit
import QuartzCore

@MainActor final class PageFlipHUD {
  private let panel: NSPanel
  private let backdrop: NSVisualEffectView
  private let contentRow = NSStackView()
  private let dotsStack = NSStackView()
  private let labelClip = NSView()
  private let titleField = NSTextField(labelWithString: "")
  private let arrowView = NSImageView()
  private var dismissWork: DispatchWorkItem?
  private var lastDotKey = ""

  init() {
    panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 140, height: 26),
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

    backdrop = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 140, height: 26))
    backdrop.material = .hudWindow
    backdrop.blendingMode = .behindWindow
    backdrop.state = .active
    backdrop.wantsLayer = true
    backdrop.layer?.cornerRadius = 13
    backdrop.layer?.masksToBounds = true
    backdrop.layer?.borderWidth = 0.75
    backdrop.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor

    dotsStack.orientation = .horizontal
    dotsStack.alignment = .centerY
    dotsStack.spacing = 4
    dotsStack.translatesAutoresizingMaskIntoConstraints = false

    labelClip.wantsLayer = true
    labelClip.layer?.masksToBounds = true
    labelClip.translatesAutoresizingMaskIntoConstraints = false

    titleField.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
    titleField.textColor = .labelColor
    titleField.lineBreakMode = .byTruncatingTail
    titleField.maximumNumberOfLines = 1
    titleField.translatesAutoresizingMaskIntoConstraints = false
    labelClip.addSubview(titleField)

    arrowView.imageScaling = .scaleProportionallyDown
    arrowView.contentTintColor = .secondaryLabelColor
    arrowView.translatesAutoresizingMaskIntoConstraints = false

    contentRow.orientation = .horizontal
    contentRow.alignment = .centerY
    contentRow.spacing = 7
    contentRow.translatesAutoresizingMaskIntoConstraints = false
    contentRow.addArrangedSubview(dotsStack)
    contentRow.addArrangedSubview(labelClip)
    contentRow.addArrangedSubview(arrowView)

    backdrop.addSubview(contentRow)
    panel.contentView = backdrop

    NSLayoutConstraint.activate([
      contentRow.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor, constant: 11),
      contentRow.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor, constant: -10),
      contentRow.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),

      titleField.leadingAnchor.constraint(equalTo: labelClip.leadingAnchor),
      titleField.trailingAnchor.constraint(equalTo: labelClip.trailingAnchor),
      titleField.centerYAnchor.constraint(equalTo: labelClip.centerYAnchor),
      labelClip.heightAnchor.constraint(equalToConstant: 18),

      arrowView.widthAnchor.constraint(equalToConstant: 10),
      arrowView.heightAnchor.constraint(equalToConstant: 10),
    ])
  }

  func show(
    pageIndex: Int,
    pageCount: Int,
    pageName: String,
    direction: Int,
    boundaryHit: Bool,
    animate: Bool,
    anchorFrame: CGRect?,
    screen: NSScreen?
  ) {
    dismissWork?.cancel()

    let safeCount = max(1, pageCount)
    let safeIndex = min(max(0, pageIndex), safeCount - 1)
    let dotKey = "\(safeIndex)/\(safeCount)"
    let wasVisible = panel.isVisible && panel.alphaValue > 0.05

    if animate && wasVisible && !boundaryHit {
      let transition = CATransition()
      transition.type = .push
      transition.subtype = direction >= 0 ? .fromBottom : .fromTop
      transition.duration = 0.20
      transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
      labelClip.layer?.add(transition, forKey: "pageFlipPush")
    }

    titleField.stringValue = pageName
    let arrowSymbol = direction >= 0 ? "chevron.down" : "chevron.up"
    let arrowConfig = NSImage.SymbolConfiguration(pointSize: 8.5, weight: .semibold)
    arrowView.image = NSImage(
      systemSymbolName: arrowSymbol, accessibilityDescription: nil
    )?.withSymbolConfiguration(arrowConfig)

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
    let dotsWidth = CGFloat(safeCount - 1) * 5 + 12 + CGFloat(max(0, safeCount - 1)) * 4
    let rawWidth = 11 + dotsWidth + 7 + textWidth + 7 + 10 + 10 + 4
    let hudWidth = min(max(rawWidth, 116), 230)
    let hudHeight: CGFloat = 26

    let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
    var origin = NSPoint(x: 0, y: 0)
    if let s = targetScreen {
      let barHeight = max(s.safeAreaInsets.top, NSStatusBar.system.thickness)
      let y = s.frame.maxY - barHeight - hudHeight - 6
      let centerX: CGFloat
      if let anchorFrame {
        centerX = anchorFrame.midX
      } else if let rightArea = s.auxiliaryTopRightArea {
        centerX = rightArea.midX
      } else {
        centerX = s.frame.maxX - 180
      }
      let clampedX = min(max(centerX - hudWidth / 2, s.frame.minX + 12), s.frame.maxX - hudWidth - 12)
      origin = NSPoint(x: round(clampedX), y: round(y))
    }

    panel.setFrame(NSRect(origin: origin, size: NSSize(width: hudWidth, height: hudHeight)), display: true)
    backdrop.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor

    if !panel.isVisible {
      panel.orderFrontRegardless()
    }

    if animate {
      if !wasVisible {
        NSAnimationContext.runAnimationGroup { ctx in
          ctx.duration = 0.13
          ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
          panel.animator().alphaValue = 1
        }
      } else {
        panel.alphaValue = 1
      }
      if boundaryHit, let layer = backdrop.layer {
        let bump = CAKeyframeAnimation(keyPath: "transform.translation.y")
        let sign: CGFloat = direction >= 0 ? -1 : 1
        bump.values = [0, 4 * sign, -1.5 * sign, 0]
        bump.duration = 0.24
        bump.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(bump, forKey: "boundaryBump")
      }
    } else {
      panel.alphaValue = 1
    }

    let work = DispatchWorkItem { [weak self] in
      guard let self else { return }
      if animate {
        NSAnimationContext.runAnimationGroup(
          { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            self.panel.animator().alphaValue = 0
          },
          completionHandler: { [weak self] in
            Task { @MainActor in
              guard let self, self.panel.alphaValue <= 0.01 else { return }
              self.panel.orderOut(nil)
            }
          }
        )
      } else {
        self.panel.alphaValue = 0
        self.panel.orderOut(nil)
      }
    }
    dismissWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.90, execute: work)
  }

  func hideImmediate() {
    dismissWork?.cancel()
    dismissWork = nil
    panel.alphaValue = 0
    panel.orderOut(nil)
  }
}
