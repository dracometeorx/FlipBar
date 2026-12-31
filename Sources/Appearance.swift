import CoreGraphics
import Foundation

enum MenuBarIcon: String, CaseIterable, Equatable {
  case chevron
  case dots
  case fold
  case grid
  case ice
  case arrowLeft

  var title: String {
    switch self {
    case .chevron: L10n.tr("icon.chevron")
    case .dots: L10n.tr("icon.dots")
    case .fold: L10n.tr("icon.fold")
    case .grid: L10n.tr("icon.grid")
    case .ice: L10n.tr("icon.ice")
    case .arrowLeft: L10n.tr("icon.arrowLeft")
    }
  }

  func symbolName(isOpen: Bool, isActive: Bool) -> String {
    switch self {
    case .chevron:
      if isOpen { return "chevron.up" }
      return isActive ? "chevron.down.circle.fill" : "chevron.down"
    case .dots:
      if isOpen || isActive { return "ellipsis.circle.fill" }
      return "ellipsis.circle"
    case .fold:
      if isOpen || isActive { return "line.3.horizontal.decrease.circle.fill" }
      return "line.3.horizontal.decrease"
    case .grid:
      if isOpen || isActive { return "square.grid.2x2.fill" }
      return "square.grid.2x2"
    case .ice:
      if isOpen { return "snowflake.circle.fill" }
      return isActive ? "snowflake" : "sparkle"
    case .arrowLeft:
      if isOpen { return "chevron.right" }
      return isActive ? "chevron.left.circle.fill" : "chevron.left"
    }
  }
}

enum AutoReturnDelay: Int, CaseIterable, Equatable {
  case off = 0
  case sec3 = 3
  case sec5 = 5
  case sec10 = 10
  case sec15 = 15

  var title: String {
    switch self {
    case .off: L10n.tr("delay.off")
    case .sec3: L10n.tr("delay.seconds", 3)
    case .sec5: L10n.tr("delay.seconds", 5)
    case .sec10: L10n.tr("delay.seconds", 10)
    case .sec15: L10n.tr("delay.seconds", 15)
    }
  }

  static func clamp(_ raw: Int) -> AutoReturnDelay {
    AutoReturnDelay(rawValue: raw) ?? .sec5
  }
}

enum OwnIconPlacement: Equatable, Hashable, Codable {
  case alwaysVisible
  case page(String)
  case alwaysHidden
}

enum HUDTheme: String, CaseIterable, Codable, Equatable {
  case system
  case liquidGlass
  case frost
  case graphite
  case tinted

  var title: String {
    switch self {
    case .system: L10n.tr("hud.theme.system")
    case .liquidGlass: L10n.tr("hud.theme.liquidGlass")
    case .frost: L10n.tr("hud.theme.frost")
    case .graphite: L10n.tr("hud.theme.graphite")
    case .tinted: L10n.tr("hud.theme.tinted")
    }
  }
}

enum HUDTintColor: String, CaseIterable, Codable, Equatable {
  case accent
  case ocean
  case violet
  case rose
  case amber
  case emerald

  var title: String {
    switch self {
    case .accent: L10n.tr("hud.color.accent")
    case .ocean: L10n.tr("hud.color.ocean")
    case .violet: L10n.tr("hud.color.violet")
    case .rose: L10n.tr("hud.color.rose")
    case .amber: L10n.tr("hud.color.amber")
    case .emerald: L10n.tr("hud.color.emerald")
    }
  }

  var rgb: (r: Double, g: Double, b: Double)? {
    switch self {
    case .accent: nil
    case .ocean: (0.14, 0.52, 0.94)
    case .violet: (0.58, 0.34, 0.94)
    case .rose: (0.92, 0.28, 0.48)
    case .amber: (0.94, 0.62, 0.14)
    case .emerald: (0.16, 0.72, 0.48)
    }
  }
}

enum HUDIndicatorStyle: String, CaseIterable, Codable, Equatable {
  case dotsAndTitle
  case numericAndTitle
  case dotsOnly

  var title: String {
    switch self {
    case .dotsAndTitle: L10n.tr("hud.indicator.dotsAndTitle")
    case .numericAndTitle: L10n.tr("hud.indicator.numericAndTitle")
    case .dotsOnly: L10n.tr("hud.indicator.dotsOnly")
    }
  }
}

enum HUDStyleMath {
  static func clampedTint(_ value: Double) -> Double {
    min(max(value, 0.0), 1.0)
  }

  static func needsReadabilityWarning(theme: HUDTheme, tint: Double) -> Bool {
    theme == .liquidGlass && clampedTint(tint) < 0.15
  }
}

enum HUDDockEdge: String, CaseIterable, Codable, Equatable {
  case none
  case top
  case bottom
  case left
  case right

  var title: String {
    switch self {
    case .none: L10n.tr("hud.dock.none")
    case .top: L10n.tr("hud.dock.top")
    case .bottom: L10n.tr("hud.dock.bottom")
    case .left: L10n.tr("hud.dock.left")
    case .right: L10n.tr("hud.dock.right")
    }
  }
}

struct DisplayHUDPlacement: Codable, Equatable {
  var normalizedX: Double
  var normalizedY: Double
  var dockEdge: HUDDockEdge
}

struct HUDSnapResult: Equatable {
  let origin: CGPoint
  let placement: DisplayHUDPlacement
  let alignedCenterX: Bool
  let alignedCenterY: Bool
  let dockedEdge: HUDDockEdge
}

enum HUDPlacementMath {
  static let edgeMargin: CGFloat = 12
  static let topBarGap: CGFloat = 6
  static let dockThreshold: CGFloat = 28
  static let centerSnapThreshold: CGFloat = 14

  static func usableBounds(
    screenFrame: CGRect,
    menuBarHeight: CGFloat,
    hudSize: CGSize
  ) -> CGRect {
    let minX = screenFrame.minX + edgeMargin
    let maxX = max(minX, screenFrame.maxX - edgeMargin - hudSize.width)
    let minY = screenFrame.minY + edgeMargin
    let maxY = max(minY, screenFrame.maxY - menuBarHeight - topBarGap - hudSize.height)
    return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
  }

  static func defaultOrigin(
    screenFrame: CGRect,
    menuBarHeight: CGFloat,
    auxTopRightMidX: CGFloat?,
    hudSize: CGSize
  ) -> CGPoint {
    let usable = usableBounds(screenFrame: screenFrame, menuBarHeight: menuBarHeight, hudSize: hudSize)
    let anchorX = auxTopRightMidX ?? (screenFrame.maxX - 240)
    let clampedX = min(max(anchorX - hudSize.width / 2, usable.minX), usable.maxX)
    return CGPoint(x: clampedX.rounded(), y: usable.maxY.rounded())
  }

  static func resolvedOrigin(
    placement: DisplayHUDPlacement?,
    screenFrame: CGRect,
    menuBarHeight: CGFloat,
    auxTopRightMidX: CGFloat?,
    hudSize: CGSize
  ) -> CGPoint {
    guard let placement else {
      return defaultOrigin(
        screenFrame: screenFrame,
        menuBarHeight: menuBarHeight,
        auxTopRightMidX: auxTopRightMidX,
        hudSize: hudSize
      )
    }
    let usable = usableBounds(screenFrame: screenFrame, menuBarHeight: menuBarHeight, hudSize: hudSize)
    let nx = min(max(placement.normalizedX, 0.0), 1.0)
    let ny = min(max(placement.normalizedY, 0.0), 1.0)
    var x = usable.minX + usable.width * CGFloat(nx)
    var y = usable.minY + usable.height * CGFloat(ny)
    switch placement.dockEdge {
    case .top: y = usable.maxY
    case .bottom: y = usable.minY
    case .left: x = usable.minX
    case .right: x = usable.maxX
    case .none: break
    }
    return CGPoint(x: x.rounded(), y: y.rounded())
  }

  static func evaluateDrag(
    rawOrigin: CGPoint,
    screenFrame: CGRect,
    menuBarHeight: CGFloat,
    hudSize: CGSize
  ) -> HUDSnapResult {
    let usable = usableBounds(screenFrame: screenFrame, menuBarHeight: menuBarHeight, hudSize: hudSize)
    var x = min(max(rawOrigin.x, usable.minX), usable.maxX)
    var y = min(max(rawOrigin.y, usable.minY), usable.maxY)

    var alignedCenterX = false
    var alignedCenterY = false
    if usable.width > 0 && abs(x - usable.midX) <= centerSnapThreshold {
      x = usable.midX
      alignedCenterX = true
    }
    if usable.height > 0 && abs(y - usable.midY) <= centerSnapThreshold {
      y = usable.midY
      alignedCenterY = true
    }

    let distTop = usable.maxY - y
    let distBottom = y - usable.minY
    let distLeft = x - usable.minX
    let distRight = usable.maxX - x

    var dockedEdge: HUDDockEdge = .none
    var bestDist = dockThreshold + 0.001
    if distTop <= dockThreshold && distTop < bestDist {
      bestDist = distTop
      dockedEdge = .top
    }
    if distBottom <= dockThreshold && distBottom < bestDist {
      bestDist = distBottom
      dockedEdge = .bottom
    }
    if distLeft <= dockThreshold && distLeft < bestDist {
      bestDist = distLeft
      dockedEdge = .left
    }
    if distRight <= dockThreshold && distRight < bestDist {
      dockedEdge = .right
    }

    switch dockedEdge {
    case .top: y = usable.maxY
    case .bottom: y = usable.minY
    case .left: x = usable.minX
    case .right: x = usable.maxX
    case .none: break
    }

    let roundedX = x.rounded()
    let roundedY = y.rounded()
    let nx = usable.width > 0 ? min(max(Double((roundedX - usable.minX) / usable.width), 0.0), 1.0) : 0.5
    let ny = usable.height > 0 ? min(max(Double((roundedY - usable.minY) / usable.height), 0.0), 1.0) : 1.0

    return HUDSnapResult(
      origin: CGPoint(x: roundedX, y: roundedY),
      placement: DisplayHUDPlacement(normalizedX: nx, normalizedY: ny, dockEdge: dockedEdge),
      alignedCenterX: alignedCenterX,
      alignedCenterY: alignedCenterY,
      dockedEdge: dockedEdge
    )
  }

  static func slideOffset(for edge: HUDDockEdge, distance: CGFloat = 6) -> CGPoint {
    switch edge {
    case .none, .top: CGPoint(x: 0, y: distance)
    case .bottom: CGPoint(x: 0, y: -distance)
    case .left: CGPoint(x: -distance, y: 0)
    case .right: CGPoint(x: distance, y: 0)
    }
  }

  static func selectTargetScreenIndex(
    pointer: CGPoint,
    hudFrame: CGRect,
    screenFrames: [CGRect],
    lastIndex: Int?
  ) -> Int? {
    guard !screenFrames.isEmpty else { return nil }
    if let pointerIdx = screenFrames.firstIndex(where: { $0.contains(pointer) }) {
      return pointerIdx
    }
    var bestIdx: Int?
    var bestArea: CGFloat = 0
    for (idx, frame) in screenFrames.enumerated() {
      let inter = frame.intersection(hudFrame)
      if !inter.isNull && !inter.isEmpty {
        let area = inter.width * inter.height
        if area > bestArea {
          bestArea = area
          bestIdx = idx
        }
      }
    }
    if let bestIdx {
      return bestIdx
    }
    if let lastIndex, screenFrames.indices.contains(lastIndex) {
      return lastIndex
    }
    return 0
  }
}

struct AppearanceConfig: Equatable {
  var menuBarIcon: MenuBarIcon = .chevron
  var showCountBadge: Bool = false
  var animateTransitions: Bool = true
  var showFocusProxy: Bool = true
  var hideMenuBarIcon: Bool = false
  var hudTheme: HUDTheme = .system
  var hudTintIntensity: Double = 0.25
  var hudTintColor: HUDTintColor = .accent
  var hudIndicatorStyle: HUDIndicatorStyle = .dotsAndTitle
  var hapticFeedback: Bool = true
  var dockGlowEnabled: Bool = true
  var dockGlowColor: HUDTintColor = .violet
  var showBatteryWidget: Bool = true
  var batteryColorStatus: Bool = true

  func statusItemTitle(
    active: Bool, hiddenCount: Int, activePageIndex: Int = 0, pageCount: Int = 2
  ) -> String {
    guard showCountBadge else { return "" }
    if activePageIndex > 0 {
      return pageCount > 2 ? " \(activePageIndex + 1)" : ""
    }
    return (active && hiddenCount > 0) ? " \(hiddenCount)" : ""
  }

  func statusItemTooltip(
    enabled: Bool, active: Bool, hiddenCount: Int, activePageIndex: Int = 0,
    activePageName: String = ""
  ) -> String {
    if activePageIndex > 0 {
      let label = activePageName.isEmpty ? L10n.tr("page.numbered", activePageIndex + 1) : activePageName
      return L10n.tr("status.tooltip.page", label)
    }
    if active && hiddenCount > 0 {
      return L10n.tr("status.tooltip.active", hiddenCount)
    }
    if enabled {
      return L10n.tr("status.tooltip.waiting")
    }
    return L10n.tr("status.tooltip.paused")
  }
}

enum SettingsSection: String, CaseIterable, Identifiable, Equatable {
  case general
  case icons
  case appearance
  case permissions

  var id: String { rawValue }

  var title: String {
    switch self {
    case .general: L10n.tr("section.general")
    case .icons: L10n.tr("section.icons")
    case .appearance: L10n.tr("section.appearance")
    case .permissions: L10n.tr("section.permissions")
    }
  }

  var symbolName: String {
    switch self {
    case .general: "gearshape.fill"
    case .icons: "menubar.rectangle"
    case .appearance: "paintbrush.fill"
    case .permissions: "checkmark.shield.fill"
    }
  }
}

enum IconFilter {
  static func matches(name: String, bundle: String, query: String) -> Bool {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return true }
    let needle = trimmed.lowercased()
    return name.lowercased().contains(needle) || bundle.lowercased().contains(needle)
  }
}

enum PermissionGuideKind: String, CaseIterable, Identifiable, Equatable {
  case accessibility
  case screenRecording
  case fullDiskAccess

  var id: String { rawValue }

  var title: String {
    switch self {
    case .accessibility: L10n.tr("permGuide.kind.ax.title")
    case .screenRecording: L10n.tr("permGuide.kind.sc.title")
    case .fullDiskAccess: L10n.tr("permGuide.kind.fda.title")
    }
  }

  var shortTitle: String {
    switch self {
    case .accessibility: L10n.tr("permGuide.kind.ax.short")
    case .screenRecording: L10n.tr("permGuide.kind.sc.short")
    case .fullDiskAccess: L10n.tr("permGuide.kind.fda.short")
    }
  }

  var subtitle: String {
    switch self {
    case .accessibility: L10n.tr("permGuide.kind.ax.subtitle")
    case .screenRecording: L10n.tr("permGuide.kind.sc.subtitle")
    case .fullDiskAccess: L10n.tr("permGuide.kind.fda.subtitle")
    }
  }

  var symbolName: String {
    switch self {
    case .accessibility: "hand.raised.fill"
    case .screenRecording: "rectangle.dashed.badge.record"
    case .fullDiskAccess: "externaldrive.fill.badge.checkmark"
    }
  }

  var settingsURLString: String {
    switch self {
    case .accessibility:
      "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    case .screenRecording:
      "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
    case .fullDiskAccess:
      "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
    }
  }

  var mayRequireRelaunch: Bool {
    switch self {
    case .accessibility: false
    case .screenRecording, .fullDiskAccess: true
    }
  }

  var supportsAutoRegistration: Bool {
    switch self {
    case .accessibility, .screenRecording: true
    case .fullDiskAccess: false
    }
  }
}

enum PermissionGuideAnchorEdge: Equatable {
  case below
  case above
  case right
  case left
  case fallback
}

struct PermissionGuidePlacement: Equatable {
  let origin: CGPoint
  let edge: PermissionGuideAnchorEdge
}

enum PermissionGuideMath {
  static let screenMargin: CGFloat = 10

  static func quartzToAppKit(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
    CGRect(
      x: rect.minX,
      y: primaryScreenHeight - rect.maxY,
      width: rect.width,
      height: rect.height
    )
  }

  static func dockedPlacement(
    targetWindowFrame: CGRect?,
    panelSize: CGSize,
    visibleScreenFrame: CGRect,
    gap: CGFloat = 12
  ) -> PermissionGuidePlacement {
    let minX = visibleScreenFrame.minX + screenMargin
    let maxX = max(minX, visibleScreenFrame.maxX - screenMargin - panelSize.width)
    let minY = visibleScreenFrame.minY + screenMargin
    let maxY = max(minY, visibleScreenFrame.maxY - screenMargin - panelSize.height)

    func clampX(_ x: CGFloat) -> CGFloat { min(max(x, minX), maxX).rounded() }
    func clampY(_ y: CGFloat) -> CGFloat { min(max(y, minY), maxY).rounded() }

    guard let target = targetWindowFrame else {
      let fx = clampX(visibleScreenFrame.midX - panelSize.width / 2)
      let fy = clampY(visibleScreenFrame.minY + max(48, visibleScreenFrame.height * 0.14))
      return PermissionGuidePlacement(origin: CGPoint(x: fx, y: fy), edge: .fallback)
    }

    let belowY = target.minY - gap - panelSize.height
    if belowY >= minY {
      let x = clampX(target.midX - panelSize.width / 2)
      return PermissionGuidePlacement(origin: CGPoint(x: x, y: belowY.rounded()), edge: .below)
    }

    let aboveY = target.maxY + gap
    if aboveY + panelSize.height <= visibleScreenFrame.maxY - screenMargin {
      let x = clampX(target.midX - panelSize.width / 2)
      return PermissionGuidePlacement(origin: CGPoint(x: x, y: aboveY.rounded()), edge: .above)
    }

    let rightX = target.maxX + gap
    if rightX + panelSize.width <= visibleScreenFrame.maxX - screenMargin {
      let y = clampY(target.midY - panelSize.height / 2)
      return PermissionGuidePlacement(origin: CGPoint(x: rightX.rounded(), y: y), edge: .right)
    }

    let leftX = target.minX - gap - panelSize.width
    if leftX >= minX {
      let y = clampY(target.midY - panelSize.height / 2)
      return PermissionGuidePlacement(origin: CGPoint(x: leftX.rounded(), y: y), edge: .left)
    }

    // All 4 directions would overlap the target window; pick the clamped candidate with minimum overlap area.
    let candidates: [PermissionGuidePlacement] = [
      PermissionGuidePlacement(
        origin: CGPoint(x: clampX(target.midX - panelSize.width / 2), y: clampY(belowY)),
        edge: .below
      ),
      PermissionGuidePlacement(
        origin: CGPoint(x: clampX(rightX), y: clampY(target.midY - panelSize.height / 2)),
        edge: .right
      ),
      PermissionGuidePlacement(
        origin: CGPoint(x: clampX(leftX), y: clampY(target.midY - panelSize.height / 2)),
        edge: .left
      ),
      PermissionGuidePlacement(
        origin: CGPoint(x: clampX(target.midX - panelSize.width / 2), y: clampY(aboveY)),
        edge: .above
      ),
    ]
    var best = candidates[0]
    var bestArea = CGFloat.greatestFiniteMagnitude
    for candidate in candidates {
      let rect = CGRect(origin: candidate.origin, size: panelSize)
      let inter = rect.intersection(target)
      let area = (inter.isNull || inter.isEmpty) ? 0 : (inter.width * inter.height)
      if area < bestArea {
        bestArea = area
        best = candidate
      }
    }
    return best
  }
}

// MARK: - Battery Widget Math (Foundation-only)

enum BatteryVisualState: Equatable {
  case discharging
  case charging
  case charged
  case pluggedNotCharging
  case lowPower
}

enum BatteryIconOverlay: Equatable {
  case none
  case bolt
  case plug
}

struct BatteryHistorySample: Codable, Equatable {
  let timestamp: TimeInterval
  let level: Int
  let isCharging: Bool
  let isLowPower: Bool
}

enum BatteryDisplayMath {
  static func visualState(
    percentage: Int,
    isPluggedIn: Bool,
    isCharging: Bool,
    isFullyCharged: Bool,
    isLowPowerMode: Bool
  ) -> BatteryVisualState {
    if isLowPowerMode {
      return .lowPower
    }
    if isCharging {
      return .charging
    }
    if isPluggedIn {
      return (isFullyCharged || percentage >= 100) ? .charged : .pluggedNotCharging
    }
    return .discharging
  }

  static func iconOverlay(isPluggedIn: Bool, isCharging: Bool) -> BatteryIconOverlay {
    if isCharging { return .bolt }
    if isPluggedIn { return .plug }
    return .none
  }

  static func formatTimeRemaining(minutes: Int?) -> String? {
    guard let minutes, minutes > 0, minutes <= 1440 else { return nil }
    return String(format: "%d:%02d", minutes / 60, minutes % 60)
  }

  static func menuBarSubtitle(
    percentage: Int,
    isPluggedIn: Bool,
    isCharging: Bool,
    isFullyCharged: Bool,
    timeToEmpty: Int?,
    timeToFull: Int?
  ) -> String? {
    if isPluggedIn && !isCharging && (isFullyCharged || percentage >= 100) {
      return nil
    }
    if isCharging {
      return formatTimeRemaining(minutes: timeToFull)
    }
    if !isPluggedIn {
      return formatTimeRemaining(minutes: timeToEmpty)
    }
    return nil
  }

  static func healthPercent(maxCapacityMah: Int?, designCapacityMah: Int?) -> Int? {
    guard let maxCap = maxCapacityMah, let designCap = designCapacityMah,
      maxCap > 0, designCap > 0
    else { return nil }
    return min(100, Int((Double(maxCap) / Double(designCap) * 100.0).rounded()))
  }

  static func powerWatts(systemLoadMilliwatts: Int?, voltageMV: Int?, amperageMA: Int?) -> Double? {
    if let mw = systemLoadMilliwatts, mw > 0 {
      return Double(mw) / 1000.0
    }
    if let mv = voltageMV, let ma = amperageMA, mv > 0 {
      return abs(Double(mv) * Double(ma)) / 1_000_000.0
    }
    return nil
  }

  static func temperatureCelsius(raw: Int?) -> Double? {
    guard let raw, raw > 0 else { return nil }
    let celsius: Double
    if raw >= 20000 {
      celsius = (Double(raw) / 100.0) - 273.15
    } else if raw >= 1000 && raw < 10000 {
      celsius = Double(raw) / 100.0
    } else if raw < 100 {
      celsius = Double(raw)
    } else {
      return nil
    }
    guard celsius >= 0 && celsius <= 100 else { return nil }
    return celsius
  }

  static func appendHistory(
    _ existing: [BatteryHistorySample],
    sample: BatteryHistorySample,
    maxCount: Int = 60,
    minInterval: TimeInterval = 120
  ) -> [BatteryHistorySample] {
    if let last = existing.last,
      sample.timestamp - last.timestamp < minInterval,
      sample.level == last.level,
      sample.isCharging == last.isCharging,
      sample.isLowPower == last.isLowPower
    {
      return existing
    }
    var updated = existing
    updated.append(sample)
    if updated.count > maxCount {
      updated.removeFirst(updated.count - maxCount)
    }
    return updated
  }
}

enum BatteryPopoverGeometry {
  static func panelFrame(
    anchorFrame: CGRect,
    visibleFrame: CGRect,
    contentSize: CGSize,
    gap: CGFloat = 6,
    margin: CGFloat = 8
  ) -> CGRect {
    let width = max(200, ceil(contentSize.width))
    let topY = min(anchorFrame.minY, visibleFrame.maxY) - gap
    let maxAvailableHeight = max(200, topY - (visibleFrame.minY + margin))
    let height = min(max(120, ceil(contentSize.height)), maxAvailableHeight)
    let originY = max(visibleFrame.minY + margin, topY - height)
    let idealX = anchorFrame.midX - width / 2
    let minX = visibleFrame.minX + margin
    let maxX = max(minX, visibleFrame.maxX - width - margin)
    let originX = min(max(idealX, minX), maxX)
    return CGRect(x: round(originX), y: round(originY), width: width, height: height)
  }
}
