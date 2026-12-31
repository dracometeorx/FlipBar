import AppKit
import SwiftUI

// MARK: - Menu Bar Status View

final class BatteryStatusBarView: NSView {
  var snapshot = BatterySnapshot() {
    didSet {
      if snapshot != oldValue {
        needsDisplay = true
      }
    }
  }
  var colorStatus = true {
    didSet {
      if colorStatus != oldValue {
        needsDisplay = true
      }
    }
  }

  private let leftPad: CGFloat = 1.0
  private let rightPad: CGFloat = 1.0
  private let batteryWidth: CGFloat = 25.0
  private let batteryHeight: CGFloat = 12.5
  private let nubWidth: CGFloat = 1.6
  private let nubGap: CGFloat = 0.7
  private let textGap: CGFloat = 3.5

  private let topFont = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .regular)
  private let bottomFont = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .regular)
  private let singleFont = NSFont.monospacedDigitSystemFont(ofSize: 12.0, weight: .regular)

  override var intrinsicContentSize: NSSize {
    NSSize(width: requiredWidth, height: NSStatusBar.system.thickness)
  }

  var requiredWidth: CGFloat {
    let pctText = "\(snapshot.percentage)%"
    let textWidth: CGFloat
    if let sub = snapshot.menuBarSubtitle {
      let w1 = ceil((pctText as NSString).size(withAttributes: [.font: topFont]).width)
      let w2 = ceil((sub as NSString).size(withAttributes: [.font: bottomFont]).width)
      textWidth = max(w1, w2)
    } else {
      textWidth = ceil((pctText as NSString).size(withAttributes: [.font: singleFont]).width)
    }
    return ceil(leftPad + batteryWidth + nubGap + nubWidth + textGap + textWidth + rightPad)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return }

    let midY = bounds.midY
    let bodyRect = NSRect(
      x: leftPad,
      y: round(midY - batteryHeight / 2),
      width: batteryWidth,
      height: batteryHeight
    )

    let isDarkMenuBar = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let ink: NSColor = isDarkMenuBar ? .white : .black
    let outlineInk = ink.withAlphaComponent(0.55)
    let fillColor = resolvedFillColor(for: snapshot.visualState, monochrome: !colorStatus, ink: ink)
    let overlay = snapshot.iconOverlay

    ctx.saveGState()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)

    // Battery body outline
    let bodyPath = NSBezierPath(roundedRect: bodyRect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3.0, yRadius: 3.0)
    bodyPath.lineWidth = 1.0
    outlineInk.setStroke()
    bodyPath.stroke()

    // Terminal nub
    let nubHeight: CGFloat = 4.6
    let nubRect = NSRect(
      x: bodyRect.maxX + nubGap,
      y: round(bodyRect.midY - nubHeight / 2),
      width: nubWidth,
      height: nubHeight
    )
    let nubPath = NSBezierPath(roundedRect: nubRect, xRadius: 0.8, yRadius: 0.8)
    outlineInk.setFill()
    nubPath.fill()

    // Inner fill bar
    let innerFull = bodyRect.insetBy(dx: 2.0, dy: 2.0)
    let pct = CGFloat(max(0, min(100, snapshot.percentage)))
    if pct > 0 {
      let fillWidth = max(2.0, innerFull.width * (pct / 100.0))
      let fillRect = NSRect(
        x: innerFull.minX,
        y: innerFull.minY,
        width: fillWidth,
        height: innerFull.height
      )
      let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 1.6, yRadius: 1.6)
      fillColor.setFill()
      fillPath.fill()
    }

    // Center cutout overlay (bolt when charging, plug when plugged in & not charging)
    if overlay != .none {
      let iconPath: NSBezierPath
      switch overlay {
      case .bolt:
        iconPath = Self.boltPath(in: bodyRect)
      case .plug:
        iconPath = Self.plugPath(in: bodyRect)
      case .none:
        iconPath = NSBezierPath()
      }

      // Punch clean transparent border around the icon
      ctx.saveGState()
      ctx.setBlendMode(.clear)
      iconPath.lineWidth = overlay == .plug ? 2.4 : 2.0
      iconPath.lineJoinStyle = .round
      iconPath.lineCapStyle = .round
      NSColor.black.setStroke()
      iconPath.stroke()
      iconPath.fill()
      ctx.restoreGState()

      // Draw crisp monochrome symbol
      ink.setFill()
      iconPath.fill()
    }

    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // Right-side percentage (+ stacked time remaining/to full)
    let textX = bodyRect.maxX + nubGap + nubWidth + textGap
    let pctText = "\(snapshot.percentage)%"
    if let subtitle = snapshot.menuBarSubtitle {
      let topAttrs: [NSAttributedString.Key: Any] = [
        .font: topFont,
        .foregroundColor: ink,
      ]
      let bottomAttrs: [NSAttributedString.Key: Any] = [
        .font: bottomFont,
        .foregroundColor: ink,
      ]
      let topSize = (pctText as NSString).size(withAttributes: topAttrs)
      let bottomSize = (subtitle as NSString).size(withAttributes: bottomAttrs)
      let lineGap: CGFloat = -2.0
      let totalH = topSize.height + bottomSize.height + lineGap
      let bottomY = round(midY - totalH / 2)
      let topY = round(bottomY + bottomSize.height + lineGap)
      let maxW = max(topSize.width, bottomSize.width)

      (pctText as NSString).draw(
        at: NSPoint(x: round(textX + (maxW - topSize.width) / 2), y: topY),
        withAttributes: topAttrs
      )
      (subtitle as NSString).draw(
        at: NSPoint(x: round(textX + (maxW - bottomSize.width) / 2), y: bottomY),
        withAttributes: bottomAttrs
      )
    } else {
      let attrs: [NSAttributedString.Key: Any] = [
        .font: singleFont,
        .foregroundColor: ink,
      ]
      let size = (pctText as NSString).size(withAttributes: attrs)
      (pctText as NSString).draw(
        at: NSPoint(x: round(textX), y: round(midY - size.height / 2)),
        withAttributes: attrs
      )
    }
  }

  private func resolvedFillColor(for state: BatteryVisualState, monochrome: Bool, ink: NSColor) -> NSColor {
    guard !monochrome else { return ink }
    if state == .lowPower {
      return NSColor(srgbRed: 0.96, green: 0.72, blue: 0.08, alpha: 1.0)
    }
    return ink
  }

  private static func boltPath(in rect: NSRect) -> NSBezierPath {
    let cx = rect.midX
    let cy = rect.midY
    let p = NSBezierPath()
    p.move(to: NSPoint(x: cx + 1.0, y: cy + 5.2))
    p.line(to: NSPoint(x: cx - 3.4, y: cy - 0.3))
    p.line(to: NSPoint(x: cx - 0.2, y: cy - 0.3))
    p.line(to: NSPoint(x: cx - 1.1, y: cy - 5.2))
    p.line(to: NSPoint(x: cx + 3.4, y: cy + 0.4))
    p.line(to: NSPoint(x: cx + 0.2, y: cy + 0.4))
    p.close()
    return p
  }

  private static func plugPath(in rect: NSRect) -> NSBezierPath {
    let cx = rect.midX
    let cy = rect.midY
    let p = NSBezierPath()
    // Left prong
    p.append(NSBezierPath(roundedRect: NSRect(x: cx - 2.3, y: cy + 1.8, width: 1.3, height: 3.5), xRadius: 0.4, yRadius: 0.4))
    // Right prong
    p.append(NSBezierPath(roundedRect: NSRect(x: cx + 1.0, y: cy + 1.8, width: 1.3, height: 3.5), xRadius: 0.4, yRadius: 0.4))
    // Plug body
    let body = NSBezierPath()
    body.move(to: NSPoint(x: cx - 3.5, y: cy + 1.9))
    body.line(to: NSPoint(x: cx + 3.5, y: cy + 1.9))
    body.line(to: NSPoint(x: cx + 3.5, y: cy - 0.2))
    body.curve(
      to: NSPoint(x: cx + 1.0, y: cy - 2.8),
      controlPoint1: NSPoint(x: cx + 3.5, y: cy - 1.8),
      controlPoint2: NSPoint(x: cx + 2.3, y: cy - 2.8)
    )
    body.line(to: NSPoint(x: cx - 1.0, y: cy - 2.8))
    body.curve(
      to: NSPoint(x: cx - 3.5, y: cy - 0.2),
      controlPoint1: NSPoint(x: cx - 2.3, y: cy - 2.8),
      controlPoint2: NSPoint(x: cx - 3.5, y: cy - 1.8)
    )
    body.close()
    p.append(body)
    // Cord stem
    p.append(NSBezierPath(roundedRect: NSRect(x: cx - 0.9, y: cy - 5.4, width: 1.8, height: 3.0), xRadius: 0.4, yRadius: 0.4))
    return p
  }
}

// MARK: - Detail Popover SwiftUI View

private func batteryAccentColor(for state: BatteryVisualState) -> Color {
  switch state {
  case .lowPower:
    return Color(red: 0.96, green: 0.72, blue: 0.08)
  case .charging, .charged, .pluggedNotCharging, .discharging:
    return Color(red: 0.30, green: 0.80, blue: 0.38)
  }
}

struct BatteryPopoverView: View {
  @ObservedObject var monitor: BatteryMonitor
  @ObservedObject var store: Store
  let onOpenActivityMonitor: () -> Void
  let onOpenBatterySettings: () -> Void

  var body: some View {
    let snap = monitor.snapshot
    let accent = batteryAccentColor(for: snap.visualState)

    VStack(spacing: 10) {
      // Header bar
      HStack {
        Button(action: onOpenActivityMonitor) {
          Image(systemName: "chart.bar.fill")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L10n.tr("battery.tooltip.activityMonitor"))

        Spacer()
        Text(L10n.tr("battery.title"))
          .font(.system(size: 13.5, weight: .semibold))
        Spacer()

        Button(action: onOpenBatterySettings) {
          Image(systemName: "gearshape")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L10n.tr("battery.tooltip.settings"))
      }

      if !snap.hasBattery {
        VStack(spacing: 8) {
          Image(systemName: "battery.0")
            .font(.system(size: 32))
            .foregroundStyle(.secondary)
          Text(L10n.tr("battery.noBattery"))
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
      } else {
        // Hero Battery Visual + Percentage + Status Badge
        VStack(spacing: 8) {
          largeBatteryHero(snapshot: snap, fillColor: accent)
            .padding(.top, 2)

          HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text("\(snap.percentage)")
              .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
            Text("%")
              .font(.system(size: 16, weight: .semibold, design: .rounded))
              .foregroundStyle(.secondary)
          }

          HStack(spacing: 6) {
            Text(snap.statusLabel)
              .font(.system(size: 11, weight: .medium))
              .foregroundStyle(snap.isLowPowerMode ? Color(red: 0.96, green: 0.72, blue: 0.08) : .secondary)
              .padding(.horizontal, 10)
              .padding(.vertical, 3)
              .background(
                (snap.isLowPowerMode
                  ? Color(red: 0.96, green: 0.72, blue: 0.08).opacity(0.16)
                  : Color.primary.opacity(0.08)),
                in: Capsule()
              )
          }
        }

        // USAGE HISTORY
        VStack(spacing: 6) {
          sectionHeader(L10n.tr("battery.section.history"))
          usageHistoryChart(samples: monitor.history)
        }

        // DETAILS
        VStack(spacing: 6) {
          sectionHeader(L10n.tr("battery.section.details"))
          VStack(spacing: 5) {
            metricRow(L10n.tr("battery.detail.source"), value: snap.sourceLabel)
            if snap.isCharging {
              let ttf = BatteryDisplayMath.formatTimeRemaining(minutes: snap.timeToFullMinutes)
                ?? L10n.tr("battery.detail.calculating")
              metricRow(L10n.tr("battery.detail.timeToFull"), value: ttf)
            } else if !snap.isPluggedIn {
              let tte = BatteryDisplayMath.formatTimeRemaining(minutes: snap.timeToEmptyMinutes)
                ?? L10n.tr("battery.detail.calculating")
              metricRow(L10n.tr("battery.detail.timeToDischarge"), value: tte)
            }
            HStack {
              Text(L10n.tr("battery.detail.lowPowerMode"))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
              Spacer()
              if monitor.isTogglingLowPowerMode {
                ProgressView()
                  .controlSize(.mini)
              } else {
                Toggle(
                  "",
                  isOn: Binding(
                    get: { snap.isLowPowerMode },
                    set: { monitor.setLowPowerMode($0) }
                  )
                )
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .help(L10n.tr("battery.detail.lowPowerMode.help"))
              }
            }
          }
        }

        // BATTERY
        VStack(spacing: 6) {
          sectionHeader(L10n.tr("battery.section.battery"))

          HStack {
            VStack(alignment: .leading, spacing: 1) {
              Text(L10n.tr("battery.metric.maxCapacity"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
              Text(snap.maxCapacityMah.map { "\($0) mAh" } ?? "—")
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
              Text(L10n.tr("battery.metric.designCapacity"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
              Text(snap.designCapacityMah.map { "\($0) mAh" } ?? "—")
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
            }
          }

          GeometryReader { geo in
            let ratio = CGFloat(min(100, max(0, snap.healthPercent ?? 100))) / 100.0
            ZStack(alignment: .leading) {
              Capsule()
                .fill(Color.primary.opacity(0.12))
              Capsule()
                .fill(Color(red: 0.30, green: 0.80, blue: 0.38))
                .frame(width: max(4, geo.size.width * ratio))
            }
          }
          .frame(height: 6)
          .padding(.bottom, 2)

          VStack(spacing: 5) {
            metricRow(
              L10n.tr("battery.metric.power"),
              value: snap.powerWatts.map { String(format: "%.2f W", $0) } ?? "—"
            )
            metricRow(
              L10n.tr("battery.metric.current"),
              value: snap.amperageMA.map { "\($0) mA" } ?? "—"
            )
            metricRow(
              L10n.tr("battery.metric.voltage"),
              value: snap.voltageVolts.map { String(format: "%.2f V", $0) } ?? "—"
            )
            metricRow(
              L10n.tr("battery.metric.health"),
              value: snap.healthPercent.map { "\($0)%" } ?? "—"
            )
            metricRow(
              L10n.tr("battery.metric.cycles"),
              value: snap.cycleCount.map { "\($0)" } ?? "—"
            )
            metricRow(
              L10n.tr("battery.metric.temperature"),
              value: snap.temperatureC.map { String(format: "%.0f°C", $0.rounded()) } ?? "—"
            )
          }
        }

        // TOP PROCESSES
        VStack(spacing: 5) {
          sectionHeader(L10n.tr("battery.section.processes"))
          HStack {
            Text(L10n.tr("battery.process.column.name"))
              .font(.system(size: 10, weight: .medium))
              .foregroundStyle(.secondary)
            Spacer()
            Text(L10n.tr("battery.process.column.usage"))
              .font(.system(size: 10, weight: .medium))
              .foregroundStyle(.secondary)
          }
          .padding(.horizontal, 2)

          if monitor.isLoadingProcesses && monitor.topProcesses.isEmpty {
            Text(L10n.tr("battery.process.loading"))
              .font(.caption)
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, minHeight: 112, alignment: .center)
          } else if monitor.topProcesses.isEmpty {
            Text(L10n.tr("battery.process.empty"))
              .font(.caption)
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, minHeight: 112, alignment: .center)
          } else {
            VStack(spacing: 4) {
              ForEach(monitor.topProcesses) { proc in
                HStack(spacing: 7) {
                  if let icon = proc.icon {
                    Image(nsImage: icon)
                      .resizable()
                      .interpolation(.high)
                      .frame(width: 15, height: 15)
                  } else {
                    Image(systemName: "app.fill")
                      .font(.system(size: 12))
                      .foregroundStyle(.secondary)
                      .frame(width: 15, height: 15)
                  }
                  Text(proc.name)
                    .font(.system(size: 11.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
                  Spacer()
                  Text(String(format: "%.1f%%", proc.cpuPercent))
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                }
              }
            }
            .frame(minHeight: 112, alignment: .top)
          }
        }
      }
    }
    .padding(12)
    .frame(width: 286)
    .fixedSize(horizontal: false, vertical: true)
  }

  private func sectionHeader(_ title: String) -> some View {
    HStack {
      Rectangle()
        .fill(Color.primary.opacity(0.08))
        .frame(height: 0.7)
      Text(title)
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.secondary)
        .tracking(0.4)
        .fixedSize()
      Rectangle()
        .fill(Color.primary.opacity(0.08))
        .frame(height: 0.7)
    }
    .padding(.vertical, 2)
  }

  private func metricRow(_ label: String, value: String) -> some View {
    HStack {
      Text(label)
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
      Spacer()
      Text(value)
        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
    }
  }

  private func largeBatteryHero(snapshot: BatterySnapshot, fillColor: Color) -> some View {
    let pct = CGFloat(max(0, min(100, snapshot.percentage))) / 100.0
    return HStack(spacing: 3) {
      ZStack(alignment: .leading) {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.42), lineWidth: 2.0)
          .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
              .fill(Color.primary.opacity(0.05))
          )
        GeometryReader { geo in
          let maxW = max(0, geo.size.width - 8)
          let fillW = pct > 0 ? max(8, maxW * pct) : 0
          RoundedRectangle(cornerRadius: 7.5, style: .continuous)
            .fill(fillColor)
            .frame(width: fillW, height: geo.size.height - 8)
            .padding(4)
        }
        if snapshot.iconOverlay != .none {
          Image(systemName: snapshot.iconOverlay == .bolt ? "bolt.fill" : "powerplug.fill")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.32), radius: 2, y: 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      .frame(width: 116, height: 50)

      RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        .fill(Color.primary.opacity(0.42))
        .frame(width: 4.5, height: 18)
    }
  }

  private func usageHistoryChart(samples: [BatteryHistorySample]) -> some View {
    let maxBars = 60
    let displaySamples = Array(samples.suffix(maxBars))
    let padCount = max(0, maxBars - displaySamples.count)

    return HStack(alignment: .bottom, spacing: 1.5) {
      ForEach(0..<padCount, id: \.self) { _ in
        RoundedRectangle(cornerRadius: 1, style: .continuous)
          .fill(Color.primary.opacity(0.06))
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      ForEach(Array(displaySamples.enumerated()), id: \.offset) { _, sample in
        let barColor: Color = {
          if sample.isLowPower { return Color(red: 0.96, green: 0.72, blue: 0.08) }
          return Color(red: 0.30, green: 0.80, blue: 0.38)
        }()
        let ratio = CGFloat(max(4, min(100, sample.level))) / 100.0
        GeometryReader { geo in
          VStack(spacing: 0) {
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: 1, style: .continuous)
              .fill(barColor)
              .frame(height: max(3, geo.size.height * ratio))
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .padding(5)
    .frame(height: 56)
    .background(
      RoundedRectangle(cornerRadius: 7, style: .continuous)
        .fill(Color.primary.opacity(0.06))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 7, style: .continuous)
        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
    )
  }
}

// MARK: - Status Item & Floating Panel Controller

private final class BatteryPopoverPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
}

private final class BatteryPopoverSurfaceView: NSVisualEffectView {
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    material = .popover
    blendingMode = .behindWindow
    state = .active
    wantsLayer = true
    layer?.cornerRadius = 14
    layer?.masksToBounds = true
    layer?.borderWidth = 0.75
    updateBorderColor()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func updateLayer() {
    super.updateLayer()
    updateBorderColor()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBorderColor()
  }

  private func updateBorderColor() {
    let appearance = effectiveAppearance
    appearance.performAsCurrentDrawingAppearance {
      layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
    }
  }
}

@MainActor final class BatteryWidgetController: NSObject {
  let monitor = BatteryMonitor()
  var onPopoverClosed: (() -> Void)?
  private var statusItem: NSStatusItem?
  private var statusView: BatteryStatusBarView?
  private var panel: BatteryPopoverPanel?
  private var hostingView: NSHostingView<BatteryPopoverView>?
  private var globalClickMonitor: Any?
  private var localEventMonitor: Any?
  private var workspaceObservers: [NSObjectProtocol] = []
  private var appResignObserver: NSObjectProtocol?
  private weak var weakStore: Store?

  override init() {
    super.init()
    monitor.onSnapshotChanged = { [weak self] _ in
      self?.syncStatusView()
      self?.repositionPanelIfOpen()
    }
    monitor.onProcessesChanged = { [weak self] in
      self?.repositionPanelIfOpen()
    }
  }

  func statusItemQuartzFrame() -> CGRect? {
    guard statusItem?.isVisible != false,
      let rect = statusItem?.button?.window?.frame,
      let primaryHeight = (NSScreen.screens.first(where: { $0.frame.origin == .zero })
        ?? NSScreen.screens.first)?.frame.height
    else { return nil }
    return CGRect(
      x: rect.minX,
      y: primaryHeight - rect.maxY,
      width: rect.width,
      height: rect.height
    )
  }

  func update(store: Store) {
    weakStore = store
    if store.appearance.showBatteryWidget {
      ensureStatusItem()
      monitor.start()
      let visible = !store.shouldHideBatteryWidget
      statusItem?.isVisible = visible
      if !visible {
        closePopover()
      }
      syncStatusView()
    } else {
      stop()
    }
  }

  func stop() {
    closePopover(notify: false)
    monitor.stop()
    if let statusItem {
      NSStatusBar.system.removeStatusItem(statusItem)
      self.statusItem = nil
      statusView = nil
    }
  }

  private func ensureStatusItem() {
    guard statusItem == nil else { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.autosaveName = "FlipBarBatteryWidget"
    if let button = item.button {
      button.title = ""
      button.image = nil
      button.target = self
      button.action = #selector(statusButtonClicked)
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
      let view = BatteryStatusBarView(frame: NSRect(x: 0, y: 0, width: 58, height: NSStatusBar.system.thickness))
      view.autoresizingMask = [.width, .height]
      button.addSubview(view)
      statusView = view
    }
    statusItem = item
  }

  @objc private func statusButtonClicked() {
    if let event = NSApp.currentEvent, event.modifierFlags.contains(.command) {
      return
    }
    if let event = NSApp.currentEvent,
      event.type == .rightMouseUp || event.modifierFlags.contains(.control)
    {
      showContextMenu()
    } else {
      togglePopover()
    }
  }

  private func syncStatusView() {
    guard let statusItem, let statusView, let store = weakStore else { return }
    statusView.snapshot = monitor.snapshot
    statusView.colorStatus = store.appearance.batteryColorStatus
    let w = statusView.requiredWidth
    statusItem.length = w
    statusView.frame = NSRect(x: 0, y: 0, width: w, height: statusItem.button?.bounds.height ?? NSStatusBar.system.thickness)
    statusView.needsDisplay = true
    if let button = statusItem.button {
      button.toolTip = "\(L10n.tr("battery.title")) · \(monitor.snapshot.percentage)% · \(monitor.snapshot.statusLabel)"
    }
  }

  private func togglePopover() {
    if panel != nil {
      closePopover()
    } else {
      openPopover()
    }
  }

  private func openPopover() {
    guard let button = statusItem?.button,
      let buttonWindow = button.window,
      let store = weakStore
    else { return }
    closePopover()

    let root = BatteryPopoverView(
      monitor: monitor,
      store: store,
      onOpenActivityMonitor: { [weak self] in
        self?.closePopover()
        self?.openActivityMonitor()
      },
      onOpenBatterySettings: { [weak self] in
        self?.closePopover()
        self?.openBatterySettings()
      }
    )

    let surface = BatteryPopoverSurfaceView(frame: .zero)
    let hosting = NSHostingView(rootView: root)
    hosting.translatesAutoresizingMaskIntoConstraints = false
    surface.addSubview(hosting)
    NSLayoutConstraint.activate([
      hosting.topAnchor.constraint(equalTo: surface.topAnchor),
      hosting.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
      hosting.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
      hosting.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
    ])
    surface.layoutSubtreeIfNeeded()
    let fitting = hosting.fittingSize

    let screen = buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens.first
    let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let frame = BatteryPopoverGeometry.panelFrame(
      anchorFrame: buttonWindow.frame,
      visibleFrame: visibleFrame,
      contentSize: CGSize(width: 286, height: fitting.height)
    )

    let newPanel = BatteryPopoverPanel(
      contentRect: frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    newPanel.isOpaque = false
    newPanel.backgroundColor = .clear
    newPanel.hasShadow = true
    newPanel.level = .popUpMenu
    newPanel.isMovable = false
    newPanel.isFloatingPanel = true
    newPanel.hidesOnDeactivate = false
    newPanel.collectionBehavior = [
      .canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary,
    ]
    newPanel.contentView = surface
    newPanel.setFrame(frame, display: true)
    newPanel.alphaValue = 0

    panel = newPanel
    hostingView = hosting
    monitor.setPopoverOpen(true)
    installDismissMonitors()

    newPanel.makeKeyAndOrderFront(nil)
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.12
      newPanel.animator().alphaValue = 1.0
    }

    DispatchQueue.main.async { [weak self] in
      self?.repositionPanelIfOpen()
    }
  }

  private func repositionPanelIfOpen() {
    guard let panel,
      let hostingView,
      let buttonWindow = statusItem?.button?.window,
      let screen = buttonWindow.screen ?? NSScreen.main
    else { return }
    panel.contentView?.layoutSubtreeIfNeeded()
    let fitting = hostingView.fittingSize
    let frame = BatteryPopoverGeometry.panelFrame(
      anchorFrame: buttonWindow.frame,
      visibleFrame: screen.visibleFrame,
      contentSize: CGSize(width: 286, height: fitting.height)
    )
    if abs(frame.height - panel.frame.height) > 1
      || abs(frame.maxY - panel.frame.maxY) > 1
      || abs(frame.minX - panel.frame.minX) > 1
    {
      panel.setFrame(frame, display: true)
    }
  }

  private func installDismissMonitors() {
    removeDismissMonitors()

    globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    ) { [weak self] _ in
      Task { @MainActor in
        self?.closePopover()
      }
    }

    localEventMonitor = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
    ) { [weak self] event in
      guard let self else { return event }
      if event.type == .keyDown {
        if event.keyCode == 53 {
          self.closePopover()
          return nil
        }
        return event
      }
      if event.window === self.panel {
        return event
      }
      if event.window === self.statusItem?.button?.window {
        return event
      }
      self.closePopover()
      return event
    }

    let wsCenter = NSWorkspace.shared.notificationCenter
    let activateObserver = wsCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
      if app?.bundleIdentifier != Bundle.main.bundleIdentifier {
        Task { @MainActor in
          self?.closePopover()
        }
      }
    }
    let spaceObserver = wsCenter.addObserver(
      forName: NSWorkspace.activeSpaceDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        self?.closePopover()
      }
    }
    workspaceObservers = [activateObserver, spaceObserver]

    appResignObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didResignActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        self?.closePopover()
      }
    }
  }

  private func removeDismissMonitors() {
    if let globalClickMonitor {
      NSEvent.removeMonitor(globalClickMonitor)
      self.globalClickMonitor = nil
    }
    if let localEventMonitor {
      NSEvent.removeMonitor(localEventMonitor)
      self.localEventMonitor = nil
    }
    let wsCenter = NSWorkspace.shared.notificationCenter
    for observer in workspaceObservers {
      wsCenter.removeObserver(observer)
    }
    workspaceObservers.removeAll()
    if let appResignObserver {
      NotificationCenter.default.removeObserver(appResignObserver)
      self.appResignObserver = nil
    }
  }

  private func closePopover(notify: Bool = true) {
    removeDismissMonitors()
    let hadPanel = panel != nil
    panel?.orderOut(nil)
    panel = nil
    hostingView = nil
    if hadPanel {
      monitor.setPopoverOpen(false)
      if notify {
        DispatchQueue.main.async { [weak self] in
          self?.onPopoverClosed?()
        }
      }
    }
  }

  private func showContextMenu() {
    closePopover()
    guard let button = statusItem?.button else { return }
    let menu = NSMenu()
    let refreshItem = menu.addItem(
      withTitle: L10n.tr("battery.menu.refresh"),
      action: #selector(refreshFromMenu),
      keyEquivalent: ""
    )
    refreshItem.target = self
    let settingsItem = menu.addItem(
      withTitle: L10n.tr("battery.menu.openSettings"),
      action: #selector(openBatterySettingsFromMenu),
      keyEquivalent: ""
    )
    settingsItem.target = self
    menu.addItem(.separator())
    let hideItem = menu.addItem(
      withTitle: L10n.tr("battery.menu.hide"),
      action: #selector(hideFromMenu),
      keyEquivalent: ""
    )
    hideItem.target = self
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
  }

  @objc private func refreshFromMenu() {
    monitor.refresh()
  }

  @objc private func openBatterySettingsFromMenu() {
    openBatterySettings()
  }

  @objc private func hideFromMenu() {
    weakStore?.setShowBatteryWidget(false)
  }

  private func openActivityMonitor() {
    let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
  }

  private func openBatterySettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
      NSWorkspace.shared.open(url)
    }
  }
}
