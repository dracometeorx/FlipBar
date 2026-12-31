import AppKit
import CoreGraphics
import QuartzCore
import SwiftUI

// MARK: - Model

@MainActor final class PermissionGuideModel: ObservableObject {
  @Published var kind: PermissionGuideKind = .accessibility
  @Published var anchorEdge: PermissionGuideAnchorEdge = .below
  @Published var isDragging = false
  @Published var isGranted = false
  @Published var showCelebration = false
  @Published var systemSettingsFound = false
  @Published var dragAppURL: URL
  @Published var isInstalledInApplications: Bool
  @Published var subtitleText: String = ""

  init() {
    let resolved = Self.resolveAppURL()
    dragAppURL = resolved.url
    isInstalledInApplications = resolved.installed
  }

  func refreshAppURL() {
    let resolved = Self.resolveAppURL()
    dragAppURL = resolved.url
    isInstalledInApplications = resolved.installed
  }

  private static func resolveAppURL() -> (url: URL, installed: Bool) {
    let current = Bundle.main.bundleURL.resolvingSymlinksInPath()
    let installed = current.path.hasPrefix("/Applications/")
      && FileManager.default.fileExists(atPath: current.path)
    return (current, installed)
  }
}

// MARK: - Native AppKit Drag Source

final class DraggableAppBadgeNSView: NSView, NSDraggingSource {
  var appURL: URL = URL(fileURLWithPath: "/Applications/FlipBar.app") {
    didSet {
      if appURL != oldValue {
        updateLabels()
      }
    }
  }
  var subtitle: String = "" {
    didSet {
      if subtitle != oldValue {
        updateLabels()
      }
    }
  }
  var onDragStateChanged: ((Bool) -> Void)?
  var onDragStartHaptic: (() -> Void)?

  private let iconView = NSImageView()
  private let nameLabel = NSTextField(labelWithString: "FlipBar.app")
  private let subLabel = NSTextField(labelWithString: "")
  private let gripView = NSImageView()
  private var trackingArea: NSTrackingArea?
  private var isHovered = false
  private var isPressed = false
  private var dragOrigin: NSPoint?
  private var didStartDragging = false
  private var cursorPushed = false

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    layer?.cornerRadius = 12
    layer?.cornerCurve = .continuous
    layer?.borderWidth = 1.0

    iconView.imageScaling = .scaleProportionallyUpOrDown
    iconView.image = NSApp.applicationIconImage
    iconView.translatesAutoresizingMaskIntoConstraints = false

    nameLabel.font = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
    nameLabel.textColor = .labelColor
    nameLabel.lineBreakMode = .byTruncatingMiddle
    nameLabel.translatesAutoresizingMaskIntoConstraints = false

    subLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
    subLabel.textColor = .secondaryLabelColor
    subLabel.lineBreakMode = .byTruncatingTail
    subLabel.translatesAutoresizingMaskIntoConstraints = false

    let textStack = NSStackView(views: [nameLabel, subLabel])
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 1
    textStack.translatesAutoresizingMaskIntoConstraints = false

    let gripConfig = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
    gripView.image = NSImage(
      systemSymbolName: "line.3.horizontal",
      accessibilityDescription: nil
    )?.withSymbolConfiguration(gripConfig)
    gripView.contentTintColor = .tertiaryLabelColor
    gripView.translatesAutoresizingMaskIntoConstraints = false

    addSubview(iconView)
    addSubview(textStack)
    addSubview(gripView)

    NSLayoutConstraint.activate([
      iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
      iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      iconView.widthAnchor.constraint(equalToConstant: 36),
      iconView.heightAnchor.constraint(equalToConstant: 36),

      textStack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 11),
      textStack.trailingAnchor.constraint(lessThanOrEqualTo: gripView.leadingAnchor, constant: -10),
      textStack.centerYAnchor.constraint(equalTo: centerYAnchor),

      gripView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
      gripView.centerYAnchor.constraint(equalTo: centerYAnchor),
      gripView.widthAnchor.constraint(equalToConstant: 18),
      gripView.heightAnchor.constraint(equalToConstant: 18),
    ])

    updateLabels()
    updateAppearance()
  }

  required init?(coder: NSCoder) {
    nil
  }

  private func updateLabels() {
    nameLabel.stringValue = appURL.lastPathComponent
    subLabel.stringValue = subtitle
    if FileManager.default.fileExists(atPath: appURL.path) {
      iconView.image = NSWorkspace.shared.icon(forFile: appURL.path)
    } else {
      iconView.image = NSApp.applicationIconImage
    }
  }

  private func updateAppearance() {
    guard let layer else { return }
    let accent = NSColor.controlAccentColor
    if isPressed {
      layer.backgroundColor = accent.withAlphaComponent(0.18).cgColor
      layer.borderColor = accent.withAlphaComponent(0.65).cgColor
    } else if isHovered {
      layer.backgroundColor = accent.withAlphaComponent(0.11).cgColor
      layer.borderColor = accent.withAlphaComponent(0.45).cgColor
    } else {
      layer.backgroundColor = NSColor.labelColor.withAlphaComponent(0.055).cgColor
      layer.borderColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateAppearance()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let trackingArea {
      removeTrackingArea(trackingArea)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    trackingArea = area
  }

  override func resetCursorRects() {
    super.resetCursorRects()
    addCursorRect(bounds, cursor: .openHand)
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }

  override var mouseDownCanMoveWindow: Bool { false }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden, alphaValue > 0 else { return nil }
    let local = convert(point, from: superview)
    return bounds.contains(local) ? self : nil
  }

  override func viewWillMove(toWindow newWindow: NSWindow?) {
    if newWindow == nil {
      popClosedHandCursorIfNeeded()
    }
    super.viewWillMove(toWindow: newWindow)
  }

  private func pushClosedHandCursor() {
    guard !cursorPushed else { return }
    NSCursor.closedHand.push()
    cursorPushed = true
  }

  private func popClosedHandCursorIfNeeded() {
    guard cursorPushed else { return }
    NSCursor.pop()
    cursorPushed = false
  }

  override func mouseEntered(with event: NSEvent) {
    isHovered = true
    updateAppearance()
  }

  override func mouseExited(with event: NSEvent) {
    isHovered = false
    updateAppearance()
  }

  override func mouseDown(with event: NSEvent) {
    dragOrigin = convert(event.locationInWindow, from: nil)
    didStartDragging = false
    isPressed = true
    pushClosedHandCursor()
    updateAppearance()
  }

  override func mouseDragged(with event: NSEvent) {
    guard let start = dragOrigin, !didStartDragging else { return }
    let current = convert(event.locationInWindow, from: nil)
    let dist = hypot(current.x - start.x, current.y - start.y)
    guard dist >= 3 else { return }

    didStartDragging = true
    let item = NSDraggingItem(pasteboardWriter: appURL.standardizedFileURL as NSURL)

    let iconSize: CGFloat = 52
    let baseIcon =
      FileManager.default.fileExists(atPath: appURL.path)
      ? NSWorkspace.shared.icon(forFile: appURL.path)
      : (NSApp.applicationIconImage ?? NSImage())
    let preview = (baseIcon.copy() as? NSImage) ?? baseIcon
    preview.size = NSSize(width: iconSize, height: iconSize)

    let dragFrame = NSRect(
      x: current.x - iconSize / 2,
      y: current.y - iconSize / 2,
      width: iconSize,
      height: iconSize
    )
    item.setDraggingFrame(dragFrame, contents: preview)

    onDragStartHaptic?()
    onDragStateChanged?(true)

    let session = beginDraggingSession(with: [item], event: event, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = true
  }

  override func mouseUp(with event: NSEvent) {
    popClosedHandCursorIfNeeded()
    dragOrigin = nil
    didStartDragging = false
    isPressed = false
    updateAppearance()
  }

  nonisolated func draggingSession(
    _ session: NSDraggingSession,
    sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    [.copy, .link, .generic]
  }

  func draggingSession(
    _ session: NSDraggingSession,
    endedAt screenPoint: NSPoint,
    operation: NSDragOperation
  ) {
    dragOrigin = nil
    didStartDragging = false
    isPressed = false
    popClosedHandCursorIfNeeded()
    updateAppearance()
    onDragStateChanged?(false)
  }
}

struct DraggableAppBadge: NSViewRepresentable {
  let appURL: URL
  let subtitle: String
  let onDragStateChanged: (Bool) -> Void
  let onDragStartHaptic: () -> Void

  func makeNSView(context: Context) -> DraggableAppBadgeNSView {
    let view = DraggableAppBadgeNSView(frame: NSRect(x: 0, y: 0, width: 320, height: 56))
    view.appURL = appURL
    view.subtitle = subtitle
    view.onDragStateChanged = onDragStateChanged
    view.onDragStartHaptic = onDragStartHaptic
    return view
  }

  func updateNSView(_ nsView: DraggableAppBadgeNSView, context: Context) {
    nsView.appURL = appURL
    nsView.subtitle = subtitle
    nsView.onDragStateChanged = onDragStateChanged
    nsView.onDragStartHaptic = onDragStartHaptic
  }
}

// MARK: - SwiftUI Floating Guide View

private struct GuidePanelBackground: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = .hudWindow
    view.blendingMode = .behindWindow
    view.state = .active
    view.wantsLayer = true
    view.layer?.cornerRadius = 18
    view.layer?.cornerCurve = .continuous
    view.layer?.masksToBounds = true
    return view
  }

  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct DirectionalFlowTrack: View {
  let edge: PermissionGuideAnchorEdge
  let isPaused: Bool

  private var chevronName: String {
    switch edge {
    case .above: "chevron.down"
    case .left: "chevron.right"
    case .right: "chevron.left"
    case .below, .fallback: "chevron.up"
    }
  }

  private var isHorizontal: Bool {
    edge == .left || edge == .right
  }

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isPaused)) { context in
      let t = context.date.timeIntervalSinceReferenceDate
      let phase = CGFloat((t.truncatingRemainder(dividingBy: 1.15)) / 1.15) * 2.6
      Group {
        if isHorizontal {
          HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { idx in
              let offsetIdx = (edge == .right) ? (2 - idx) : idx
              chevron(index: offsetIdx, phase: phase)
            }
          }
        } else {
          VStack(spacing: -2) {
            ForEach(0..<3, id: \.self) { idx in
              let offsetIdx = (edge == .above) ? idx : (2 - idx)
              chevron(index: offsetIdx, phase: phase)
            }
          }
        }
      }
      .frame(height: 28)
    }
  }

  private func chevron(index: Int, phase: CGFloat) -> some View {
    let distance = abs(phase - CGFloat(index))
    let opacity = isPaused ? 0.35 : max(0.18, 1.0 - distance * 0.42)
    return Image(systemName: chevronName)
      .font(.system(size: 10.5, weight: .bold))
      .foregroundStyle(Color.accentColor.opacity(opacity))
  }
}

struct PermissionGuideContentView: View {
  @ObservedObject var model: PermissionGuideModel
  @ObservedObject var store: Store
  let onSelectKind: (PermissionGuideKind) -> Void
  let onOpenSettings: () -> Void
  let onRevealInFinder: () -> Void
  let onRecheck: () -> Void
  let onClose: () -> Void

  private var instructionKey: String {
    if model.kind.supportsAutoRegistration {
      return "permGuide.instruction.autoRegister"
    }
    switch model.anchorEdge {
    case .above: return "permGuide.instruction.above"
    case .left: return "permGuide.instruction.left"
    case .right: return "permGuide.instruction.right"
    case .below, .fallback: return "permGuide.instruction.below"
    }
  }

  private func isKindGranted(_ kind: PermissionGuideKind) -> Bool {
    switch kind {
    case .accessibility: store.trusted
    case .screenRecording: store.screenCaptureGranted
    case .fullDiskAccess: store.fullDiskAccessGranted
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      // Header
      HStack(alignment: .center, spacing: 10) {
        ZStack {
          RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(
              (model.showCelebration || model.isGranted ? Color.green : Color.accentColor)
                .opacity(0.16)
            )
            .frame(width: 30, height: 30)
          Image(systemName: model.showCelebration ? "checkmark.circle.fill" : model.kind.symbolName)
            .font(.system(size: 14.5, weight: .semibold))
            .foregroundStyle(
              model.showCelebration || model.isGranted ? Color.green : Color.accentColor
            )
        }
        VStack(alignment: .leading, spacing: 1) {
          Text(model.kind.title)
            .font(.system(size: 13.5, weight: .semibold))
          Text(model.kind.subtitle)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer(minLength: 6)
        Button(action: onClose) {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 15))
            .foregroundStyle(.secondary.opacity(0.8))
        }
        .buttonStyle(.plain)
        .help(L10n.tr("permGuide.close.help"))
      }

      // Compact 3-permission switcher
      HStack(spacing: 5) {
        ForEach(PermissionGuideKind.allCases) { item in
          let selected = model.kind == item
          let granted = isKindGranted(item)
          Button {
            onSelectKind(item)
          } label: {
            HStack(spacing: 4) {
              if granted {
                Image(systemName: "checkmark.circle.fill")
                  .font(.system(size: 9.5))
                  .foregroundStyle(.green)
              }
              Text(item.shortTitle)
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(
              selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.045),
              in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                  selected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.06),
                  lineWidth: 0.8
                )
            )
          }
          .buttonStyle(.plain)
        }
      }

      if model.showCelebration {
        VStack(spacing: 8) {
          Image(systemName: "checkmark.seal.fill")
            .font(.system(size: 38))
            .foregroundStyle(.green)
          Text(L10n.tr("permGuide.granted.title", model.kind.shortTitle))
            .font(.system(size: 15, weight: .semibold))
          Text(L10n.tr("permGuide.granted.subtitle"))
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .transition(.scale(scale: 0.92).combined(with: .opacity))
      } else {
        VStack(spacing: 6) {
          DirectionalFlowTrack(edge: model.anchorEdge, isPaused: model.isDragging)

          Text(L10n.tr(instructionKey))
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.primary.opacity(0.88))
            .multilineTextAlignment(.center)

          DraggableAppBadge(
            appURL: model.dragAppURL,
            subtitle: L10n.tr("permGuide.badge.subtitle"),
            onDragStateChanged: { dragging in
              withAnimation(.easeInOut(duration: 0.16)) {
                model.isDragging = dragging
              }
            },
            onDragStartHaptic: {
              Haptics.alignCenter(enabled: store.appearance.hapticFeedback)
            }
          )
          .frame(height: 56)
          .padding(.top, 2)
        }
        .padding(.vertical, 2)

        VStack(alignment: .leading, spacing: 3) {
          if !model.isInstalledInApplications {
            Label(L10n.tr("permGuide.tip.installFirst"), systemImage: "exclamationmark.triangle.fill")
              .font(.system(size: 10.5))
              .foregroundStyle(.orange)
          }
          Label(L10n.tr("permGuide.tip.alreadyListed"), systemImage: "info.circle")
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
          if model.kind.mayRequireRelaunch {
            Label(L10n.tr("permGuide.tip.relaunch"), systemImage: "arrow.clockwise.circle")
              .font(.system(size: 10.5))
              .foregroundStyle(.secondary)
          }
        }

        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 5) {
            Circle()
              .fill(model.isGranted ? Color.green : Color.orange)
              .frame(width: 6, height: 6)
            Text(
              model.isGranted
                ? L10n.tr("permGuide.status.granted")
                : L10n.tr("permGuide.status.waiting")
            )
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            Spacer()
            Button(L10n.tr("permGuide.action.recheck"), action: onRecheck)
              .controlSize(.small)
          }
          HStack(spacing: 8) {
            Button(L10n.tr("permGuide.action.revealFinder"), action: onRevealInFinder)
              .controlSize(.small)
            Spacer()
            Button(L10n.tr("permGuide.action.openSettings"), action: onOpenSettings)
              .controlSize(.small)
          }
        }
      }
    }
    .padding(16)
    .frame(width: 392)
    .background(GuidePanelBackground())
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .strokeBorder(
          LinearGradient(
            colors: [Color.white.opacity(0.32), Color.primary.opacity(0.12)],
            startPoint: .top,
            endPoint: .bottom
          ),
          lineWidth: 0.9
        )
    )
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
  }
}

// MARK: - Floating Companion Controller

private final class GuidePanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

@MainActor final class PermissionGuideController {
  private let model = PermissionGuideModel()
  private var panel: GuidePanel?
  private var hostingView: NSHostingView<PermissionGuideContentView>?
  private var trackTimer: Timer?
  private var pollTimer: Timer?
  private var autoDismissWork: DispatchWorkItem?
  private var keyMonitor: Any?
  private var weakStore: Store?
  private var wasInitiallyGranted = false
  private var checkingFDA = false
  private var visibilityGeneration: UInt64 = 0
  private var userMovedPanel = false
  private var lastProgrammaticOrigin: CGPoint?

  private let panelWidth: CGFloat = 392

  func show(kind: PermissionGuideKind, store: Store, openSettings: Bool = true) {
    weakStore = store
    visibilityGeneration &+= 1
    userMovedPanel = false
    lastProgrammaticOrigin = nil
    autoDismissWork?.cancel()
    autoDismissWork = nil
    model.refreshAppURL()
    model.kind = kind
    model.showCelebration = false
    model.isDragging = false

    let initialGranted = currentGrantState(for: kind, store: store)
    wasInitiallyGranted = initialGranted
    model.isGranted = initialGranted

    if panel == nil {
      let p = GuidePanel(
        contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: 270),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
      )
      p.isOpaque = false
      p.backgroundColor = .clear
      p.hasShadow = true
      p.level = .floating
      p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
      p.hidesOnDeactivate = false
      p.isMovableByWindowBackground = true
      p.animationBehavior = .utilityWindow

      let root = PermissionGuideContentView(
        model: model,
        store: store,
        onSelectKind: { [weak self] nextKind in
          self?.switchKind(to: nextKind, openSettings: true)
        },
        onOpenSettings: { [weak self] in
          guard let self else { return }
          self.openSystemSettings(for: self.model.kind)
        },
        onRevealInFinder: { [weak self] in
          guard let self else { return }
          NSWorkspace.shared.activateFileViewerSelecting([self.model.dragAppURL])
        },
        onRecheck: { [weak self] in
          self?.pollPermissionNow(force: true)
        },
        onClose: { [weak self] in
          self?.hide()
        }
      )
      let host = NSHostingView(rootView: root)
      host.translatesAutoresizingMaskIntoConstraints = false
      p.contentView = host
      panel = p
      hostingView = host
    }

    if openSettings {
      openSystemSettings(for: kind)
    }

    repositionPanel(animated: false)
    panel?.alphaValue = 0
    panel?.orderFrontRegardless()
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.20
      ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
      panel?.animator().alphaValue = 1
    }

    startTracking()
    startPolling()
    installEscapeMonitor()
  }

  func hide() {
    visibilityGeneration &+= 1
    let gen = visibilityGeneration
    autoDismissWork?.cancel()
    autoDismissWork = nil
    stopTimers()
    removeEscapeMonitor()
    guard let p = panel, p.isVisible else { return }
    NSAnimationContext.runAnimationGroup(
      { ctx in
        ctx.duration = 0.18
        ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
        p.animator().alphaValue = 0
      },
      completionHandler: { [weak self] in
        Task { @MainActor in
          guard let self, gen == self.visibilityGeneration else { return }
          self.panel?.orderOut(nil)
        }
      }
    )
  }

  func hideImmediate() {
    visibilityGeneration &+= 1
    autoDismissWork?.cancel()
    autoDismissWork = nil
    stopTimers()
    removeEscapeMonitor()
    panel?.alphaValue = 0
    panel?.orderOut(nil)
  }

  private func switchKind(to kind: PermissionGuideKind, openSettings: Bool) {
    userMovedPanel = false
    lastProgrammaticOrigin = nil
    autoDismissWork?.cancel()
    autoDismissWork = nil
    model.kind = kind
    model.showCelebration = false
    if let store = weakStore {
      let granted = currentGrantState(for: kind, store: store)
      wasInitiallyGranted = granted
      model.isGranted = granted
    }
    if openSettings {
      openSystemSettings(for: kind)
    }
    repositionPanel(animated: true)
    pollPermissionNow(force: true)
  }

  private func openSystemSettings(for kind: PermissionGuideKind) {
    switch kind {
    case .accessibility:
      if !MenuAccess.trusted() {
        let opts =
          [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
      }
    case .screenRecording:
      if !MenuBarSlideTransition.screenCaptureGranted() {
        _ = CGRequestScreenCaptureAccess()
      }
    case .fullDiskAccess:
      break
    }
    if let url = URL(string: kind.settingsURLString) {
      NSWorkspace.shared.open(url)
    }
  }

  private func currentGrantState(for kind: PermissionGuideKind, store: Store) -> Bool {
    switch kind {
    case .accessibility: MenuAccess.trusted()
    case .screenRecording: MenuBarSlideTransition.screenCaptureGranted()
    case .fullDiskAccess: store.fullDiskAccessGranted
    }
  }

  private func startTracking() {
    trackTimer?.invalidate()
    trackTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
      Task { @MainActor in
        self?.repositionPanel(animated: true)
      }
    }
  }

  private func startPolling() {
    pollTimer?.invalidate()
    pollTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
      Task { @MainActor in
        self?.pollPermissionNow(force: false)
      }
    }
  }

  private func stopTimers() {
    trackTimer?.invalidate()
    trackTimer = nil
    pollTimer?.invalidate()
    pollTimer = nil
  }

  private func installEscapeMonitor() {
    removeEscapeMonitor()
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      if event.keyCode == 53 {
        self?.hide()
        return nil
      }
      return event
    }
  }

  private func removeEscapeMonitor() {
    if let keyMonitor {
      NSEvent.removeMonitor(keyMonitor)
      self.keyMonitor = nil
    }
  }

  private func pollPermissionNow(force: Bool) {
    guard let store = weakStore else { return }
    let activeKind = model.kind

    switch activeKind {
    case .accessibility:
      let granted = MenuAccess.trusted()
      applyPollResult(kind: activeKind, granted: granted, store: store, force: force)

    case .screenRecording:
      let granted = MenuBarSlideTransition.screenCaptureGranted()
      applyPollResult(kind: activeKind, granted: granted, store: store, force: force)

    case .fullDiskAccess:
      guard !checkingFDA else { return }
      checkingFDA = true
      DispatchQueue.global(qos: .utility).async { [weak self] in
        let result = FocusDetector.probe()
        DispatchQueue.main.async { [weak self] in
          guard let self else { return }
          self.checkingFDA = false
          store.applyFocusProbeResult(result)
          guard self.model.kind == .fullDiskAccess else { return }
          self.applyPollResult(
            kind: .fullDiskAccess,
            granted: result.fullDiskAccessGranted,
            store: store,
            force: force
          )
        }
      }
    }
  }

  private func applyPollResult(
    kind: PermissionGuideKind,
    granted: Bool,
    store: Store,
    force: Bool
  ) {
    let changed = model.isGranted != granted
    if changed {
      model.isGranted = granted
    }
    if changed || force {
      store.refresh()
    }
    if granted && !wasInitiallyGranted && !model.showCelebration {
      withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
        model.showCelebration = true
      }
      Haptics.dockSnap(enabled: store.appearance.hapticFeedback)
      repositionPanel(animated: true)
      autoDismissWork?.cancel()
      let work = DispatchWorkItem { [weak self] in
        Task { @MainActor in
          self?.hide()
        }
      }
      autoDismissWork = work
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    } else if !granted && wasInitiallyGranted {
      wasInitiallyGranted = false
    }
  }

  private func systemSettingsWindowFrameAppKit() -> CGRect? {
    guard
      let primaryHeight = (NSScreen.screens.first(where: { $0.frame.origin == .zero })
        ?? NSScreen.screens.first)?.frame.height
    else { return nil }

    let settingsPIDs = Set(
      NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences")
        .map(\.processIdentifier)
    )
    guard !settingsPIDs.isEmpty,
      let list = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    else { return nil }

    var bestRect: CGRect?
    var bestArea: CGFloat = 0
    for info in list {
      guard let pidNum = info[kCGWindowOwnerPID as String] as? NSNumber,
        settingsPIDs.contains(pid_t(pidNum.int32Value)),
        let layer = info[kCGWindowLayer as String] as? Int,
        layer == 0,
        let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
        let quartzRect = CGRect(dictionaryRepresentation: boundsDict),
        quartzRect.width >= 300,
        quartzRect.height >= 200
      else { continue }
      let area = quartzRect.width * quartzRect.height
      if area > bestArea {
        bestArea = area
        bestRect = PermissionGuideMath.quartzToAppKit(quartzRect, primaryScreenHeight: primaryHeight)
      }
    }
    return bestRect
  }

  private func repositionPanel(animated: Bool) {
    guard let panel, !model.isDragging else { return }

    if let last = lastProgrammaticOrigin,
      panel.isVisible,
      hypot(panel.frame.origin.x - last.x, panel.frame.origin.y - last.y) > 4.0
    {
      userMovedPanel = true
    }

    let targetRect = systemSettingsWindowFrameAppKit()
    let found = targetRect != nil
    if model.systemSettingsFound != found {
      model.systemSettingsFound = found
    }

    if userMovedPanel {
      return
    }

    hostingView?.layoutSubtreeIfNeeded()
    let fitted = hostingView?.fittingSize ?? CGSize(width: panelWidth, height: 270)
    let panelSize = CGSize(width: panelWidth, height: max(180, fitted.height.rounded(.up)))

    let referenceScreen: NSScreen? = {
      if let targetRect {
        let mid = NSPoint(x: targetRect.midX, y: targetRect.midY)
        return NSScreen.screens.first(where: { $0.frame.contains(mid) })
          ?? NSScreen.screens.first(where: { $0.frame.intersects(targetRect) })
      }
      return NSScreen.main ?? NSScreen.screens.first
    }()
    guard let screen = referenceScreen else { return }

    let placement = PermissionGuideMath.dockedPlacement(
      targetWindowFrame: targetRect,
      panelSize: panelSize,
      visibleScreenFrame: screen.visibleFrame
    )
    if model.anchorEdge != placement.edge {
      model.anchorEdge = placement.edge
    }

    let nextFrame = NSRect(origin: placement.origin, size: panelSize)
    let current = panel.frame
    let delta =
      abs(current.origin.x - nextFrame.origin.x)
      + abs(current.origin.y - nextFrame.origin.y)
      + abs(current.size.width - nextFrame.size.width)
      + abs(current.size.height - nextFrame.size.height)
    guard delta > 1.0 else {
      lastProgrammaticOrigin = current.origin
      return
    }

    lastProgrammaticOrigin = nextFrame.origin
    if animated && panel.isVisible {
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = 0.14
        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
        panel.animator().setFrame(nextFrame, display: true)
      }
    } else {
      panel.setFrame(nextFrame, display: true)
    }
  }
}
